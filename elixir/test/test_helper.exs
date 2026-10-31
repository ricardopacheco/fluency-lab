# :integration precisa do Judge real, no Docker (mix test --include integration).
# :requires_ai precisa da IA do Dell (mix test --include requires_ai). Ver docs/08, "Testes".
ExUnit.start(exclude: [:integration, :requires_ai])
Ecto.Adapters.SQL.Sandbox.mode(FluencyLab.Repo, :manual)
