defmodule FluencyLab.Judge do
  @moduledoc """
  Fala com o serviço Python de julgamento (docs/08, "Contextos").

  O contrato está em `data/contracts/judge/v1.json`. A implementação vem da configuração:
  `FluencyLab.Judge.HTTP` de verdade e `FluencyLab.Judge.Mock` (Mox) nos testes.

  ## O pacote

  O app diz qual pacote carregou com `t:pack/0`: a versão e o `content_sha256` do manifesto. Os dois
  vão juntos porque a mesma versão pode ter outro conteúdo no serviço, como um pacote refeito sem
  subir a versão. O app recusa os dois casos (docs/03, regra 8 da carga).

  ## Erros de `judge/3`

    * `:no_pack`: o serviço está de pé, sem pacote válido. `health/0` traz o motivo;
    * `{:unavailable, motivo}`: o serviço não respondeu (fora do ar ou estourou o tempo);
    * `:unknown_item`: o pacote carregado não tem esse item;
    * `:answer_too_long`: a resposta passou do limite do contrato, o 413 ou o 422 `string_too_long`;
    * `:answer_not_speech`: uma "palavra" passou do limite, o 422 `value_error` em `answer`, e não é fala;
    * `:invalid_request`: o pedido foi recusado por outro motivo;
    * `{:pack_mismatch, %{expected: pacote, got: pacote}}`: o serviço está em outro pacote, pela versão
      ou pelo conteúdo. Vale para toda resposta com versão, e o veredito não é entregue;
    * `:out_of_contract`: a resposta não segue o contrato, inclusive por trazer um valor desconhecido.

  ## A resposta do usuário

  A resposta nunca aparece num log, num erro ou num `inspect` vindos daqui: os erros só carregam
  átomos e pacotes conferidos, e o `span` de `FluencyLab.Judge.Hit`, que é o que foi falado, fica
  fora do `inspect`. Quem chama precisa cuidar do mesmo com a resposta que guarda.
  """

  alias FluencyLab.Judge.{Status, Verdict}

  @typedoc "Um pacote: a versão e o `content_sha256` do manifesto."
  @type pack :: %{version: String.t(), content_sha256: String.t()}

  @type unavailable :: {:unavailable, reason :: term()}

  @type judge_error ::
          :no_pack
          | unavailable()
          | :unknown_item
          | :answer_too_long
          | :answer_not_speech
          | :invalid_request
          | {:pack_mismatch, %{expected: pack(), got: pack()}}
          | :out_of_contract

  @callback judge(item_id :: String.t(), answer :: String.t(), pack :: pack()) ::
              {:ok, Verdict.t()} | {:error, judge_error()}

  @callback health() ::
              {:ok, Status.t()}
              | {:error, {:no_pack, Status.t()} | unavailable() | :out_of_contract}

  @callback reload() ::
              {:ok, Status.t()}
              | {:error, {:rejected, Status.t()} | unavailable() | :out_of_contract}

  @doc """
  Julga `answer` no item `item_id`. `pack` é o pacote que o app carregou: com outra versão ou outro
  `content_sha256` na resposta, devolve `{:error, {:pack_mismatch, _}}`.
  """
  def judge(item_id, answer, pack), do: impl().judge(item_id, answer, pack)

  @doc "A saúde do serviço. Sem pacote válido, `{:error, {:no_pack, status}}` traz os `problems`."
  def health, do: impl().health()

  @doc """
  Pede para o serviço ler o pacote de novo. Com um pacote ruim, `{:error, {:rejected, status}}`, e o
  que estava carregado continua.
  """
  def reload, do: impl().reload()

  defp impl, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:impl]
end
