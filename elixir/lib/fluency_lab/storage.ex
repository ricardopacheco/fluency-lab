defmodule FluencyLab.Storage do
  @moduledoc """
  O S3 local, o VersityGW: enviar, apagar e listar objetos no bucket do banco (docs/08, "Contextos" e "A voz
  na tentativa"). Quem decide o que vai para lá é o domínio, como o `FluencyLab.Recordings`.

  A implementação vem da configuração: `FluencyLab.Storage.S3`, o cliente, que entra com a voz
  (`SPEECH_URL`; `config/runtime.exs`); `FluencyLab.Storage.NotConfigured`, sem a voz, em que nada sai; e,
  nos testes, o `FluencyLab.Storage.Mock` (Mox).

  ## O bucket

  Um por banco, com o nome do arquivo do banco, sem a extensão e com `_` trocado por `-`, porque o S3
  recusa `_`: `fluency-lab`, `fluency-lab-dev-voice` e `fluency-lab-test`. Uma variável própria poderia
  ligar o banco de desenvolvimento ao bucket da produção. Um nome que o S3 não aceita impede a subida
  (`FluencyLab.Recordings.Startup`). A chave `:bucket` desta configuração troca o nome nos testes de
  `:integration`, que criam um bucket por teste; nenhum arquivo de configuração a define.

  ## Erros

    * `:not_configured`: sem o S3 nesta instalação, ou sem o endereço ou as credenciais. Nada saiu;
    * `{:status, código}`: o S3 respondeu com erro, como 404 sem o bucket ou 400 num `Content-MD5` que não
      confere;
    * `{:unavailable, motivo}`: o serviço não respondeu, pelo motivo do transporte (`:econnrefused`,
      `:timeout`, `:closed`...). Num envio, não se sabe se o objeto ficou;
    * `:out_of_contract`: a resposta não é a que o S3 dá.

  Os erros não carregam o pedido, porque o `inspect` de um `Req.Request` mostra o corpo, que é a voz.
  """

  alias FluencyLab.Repo

  @type key :: String.t()
  @type error ::
          :not_configured | {:status, pos_integer()} | {:unavailable, term()} | :out_of_contract

  @typedoc "Uma página da listagem: as chaves, em ordem, e a marca da próxima, ou `nil` na última."
  @type page :: %{keys: [key()], next: String.t() | nil}

  @doc "Envia `body` para `key`, com o `Content-MD5`, que o S3 confere."
  @callback put(key(), body :: binary()) :: :ok | {:error, error()}

  @doc "Apaga `key`. Apagar o que não existe também é `:ok`, como no S3."
  @callback delete(key()) :: :ok | {:error, error()}

  @doc "Uma página das chaves que começam com `prefix`, a partir da marca `continuation` (`nil` no começo)."
  @callback list(prefix :: String.t(), continuation :: String.t() | nil) ::
              {:ok, page()} | {:error, error()}

  @doc "Se o bucket existe: `:ok`, ou `{:error, {:status, 404}}`."
  @callback head_bucket() :: :ok | {:error, error()}

  @doc "Cria o bucket. Se ele já existe, o S3 responde `{:status, 409}`."
  @callback create_bucket() :: :ok | {:error, error()}

  def put(key, body), do: impl().put(key, body)
  def delete(key), do: impl().delete(key)
  def list(prefix, continuation), do: impl().list(prefix, continuation)
  def head_bucket, do: impl().head_bucket()
  def create_bucket, do: impl().create_bucket()

  @doc "A implementação em uso."
  @spec impl() :: module()
  def impl, do: Application.fetch_env!(:fluency_lab, __MODULE__)[:impl]

  @doc """
  O bucket de um banco, por padrão o em uso (veja o módulo).

      iex> FluencyLab.Storage.bucket("/storage/db/fluency_lab.db")
      "fluency-lab"
  """
  @spec bucket(Path.t()) :: String.t()
  def bucket(database \\ Repo.config()[:database]) do
    Application.get_env(:fluency_lab, __MODULE__)[:bucket] ||
      database |> Path.basename(Path.extname(database)) |> String.replace("_", "-")
  end

  @doc """
  Se o S3 aceita o nome: de 3 a 63 caracteres, só letras minúsculas, dígitos, `.` e `-`, começando e
  terminando por letra ou dígito, sem `..` e sem a forma de um endereço IP.
  """
  @spec valid_bucket?(String.t()) :: boolean()
  def valid_bucket?(name) do
    Regex.match?(~r/^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]\z/, name) and
      not String.contains?(name, "..") and
      not Regex.match?(~r/^\d+\.\d+\.\d+\.\d+\z/, name)
  end
end
