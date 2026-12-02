# SPDX-FileCopyrightText: 2019 ash contributors <https://github.com/ash-project/ash/graphs/contributors>
#
# SPDX-License-Identifier: MIT

defmodule Ash.Test.Actions.AtomicUpdateTimeoutTest do
  use ExUnit.Case, async: true

  defmodule RecordingEts do
    use Spark.Dsl.Extension,
      sections: Ash.DataLayer.Ets.sections(),
      transformers: Ash.DataLayer.Ets.transformers()

    @behaviour Ash.DataLayer

    callbacks = Ash.DataLayer.behaviour_info(:callbacks)

    for {name, arity} = function <- Ash.DataLayer.Ets.__info__(:functions),
        function in callbacks,
        name not in [:can?, :update, :update_query] do
      args = Macro.generate_arguments(arity, __MODULE__)
      @impl true
      def unquote(name)(unquote_splicing(args)),
        do: Ash.DataLayer.Ets.unquote(name)(unquote_splicing(args))
    end

    @impl true
    def can?(_, :timeout), do: true
    def can?(resource, feature), do: Ash.DataLayer.Ets.can?(resource, feature)

    @impl true
    def update_query(query, changeset, resource, opts) do
      send(self(), {:timeout, changeset.timeout})
      Ash.DataLayer.Ets.update_query(query, changeset, resource, opts)
    end

    @impl true
    def update(resource, changeset) do
      send(self(), {:timeout, changeset.timeout})
      Ash.DataLayer.Ets.update(resource, changeset)
    end
  end

  defmodule Item do
    use Ash.Resource, domain: Ash.Test.Domain, data_layer: RecordingEts

    ets do
      private? true
    end

    attributes do
      uuid_primary_key :id
      attribute :value, :integer, public?: true
    end

    actions do
      defaults [:read, create: [:value]]

      update :update do
        primary? true
        accept [:value]
      end

      update :non_atomic do
        accept [:value]
        require_atomic? false
      end
    end
  end

  setup do
    {:ok, item: Ash.create!(Item, %{value: 1})}
  end

  test "atomic update keeps the timeout", %{item: item} do
    Ash.update!(item, %{value: 2}, timeout: 500)
    assert_received {:timeout, 500}
  end

  test "atomic bulk update keeps the timeout" do
    Ash.bulk_update!(Item, :update, %{value: 2}, strategy: :atomic, timeout: 500)
    assert_received {:timeout, 500}
  end

  test "non-atomic update keeps the timeout", %{item: item} do
    Ash.update!(item, %{value: 2}, action: :non_atomic, atomic_upgrade?: false, timeout: 500)
    assert_received {:timeout, 500}
  end
end
