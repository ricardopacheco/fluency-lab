defmodule FluencyLab.Judge do
  @moduledoc """
  Fala com o serviço Python de julgamento (docs/08, "Contextos").

  O contrato está em `data/contracts/judge/v1.json`. A implementação vem da configuração:
  `FluencyLab.Judge.HTTP` de verdade e `FluencyLab.Judge.Mock` (Mox) nos testes.

  ## Erros de `judge/3`

    * `:no_pack`: o serviço está de pé, sem pacote válido. `health/0` traz o motivo;
    * `{:unavailable, motivo}`: o serviço não respondeu (fora do ar ou estourou o tempo);
    * `:unknown_item`: o pacote carregado não tem esse item;
    * `:answer_too_long`: a resposta passou do limite do contrato;
    * `:invalid_request`: o pedido foi recusado por outro motivo;
    * `{:pack_mismatch, %{expected: versão, got: versão}}`: o serviço está em outra versão do pacote.
      Vale para toda resposta com versão, e o veredito não é entregue (docs/03, regra 8 da carga);
    * `:out_of_contract`: a resposta não segue o contrato, inclusive por trazer um valor desconhecido.

  ## A resposta do usuário

  A resposta nunca aparece num log, num erro ou num `inspect` vindos daqui: os erros só carregam
  átomos e versões conferidas, e o `span` de `FluencyLab.Judge.Hit`, que é o que foi falado, fica
  fora do `inspect`. Quem chama precisa cuidar do mesmo com a resposta que guarda.
  """

  alias FluencyLab.Judge.{Status, Verdict}

  @type unavailable :: {:unavailable, reason :: term()}

  @type judge_error ::
          :no_pack
          | unavailable()
          | :unknown_item
          | :answer_too_long
          | :invalid_request
          | {:pack_mismatch, %{expected: String.t(), got: String.t()}}
          | :out_of_contract

  @callback judge(item_id :: String.t(), answer :: String.t(), pack_version :: String.t()) ::
              {:ok, Verdict.t()} | {:error, judge_error()}

  @callback health() ::
              {:ok, Status.t()}
              | {:error, {:no_pack, Status.t()} | unavailable() | :out_of_contract}

  @callback reload() ::
              {:ok, Status.t()}
              | {:error, {:rejected, Status.t()} | unavailable() | :out_of_contract}

  @doc """
  Julga `answer` no item `item_id`. `pack_version` é a versão que o app carregou: com outra versão
  na resposta, devolve `{:error, {:pack_mismatch, _}}`.
  """
  def judge(item_id, answer, pack_version), do: impl().judge(item_id, answer, pack_version)

  @doc "A saúde do serviço. Sem pacote válido, `{:error, {:no_pack, status}}` traz os `problems`."
  def health, do: impl().health()

  @doc """
  Pede para o serviço ler o pacote de novo. Com um pacote ruim, `{:error, {:rejected, status}}`, e o
  que estava carregado continua.
  """
  def reload, do: impl().reload()

  defp impl, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:impl]
end
