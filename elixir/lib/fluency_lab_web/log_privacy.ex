defmodule FluencyLabWeb.LogPrivacy do
  @moduledoc """
  Tira a fala do usuário do relatório de crash de um LiveView (regra 1).

  Quando um LiveView cai, o `GenServer` por baixo gera um relatório, e o tradutor padrão do `Logger` escreve
  em qualquer nível a última mensagem e o motivo; o nível `:debug` acrescenta o estado. Numa queda no envio, a
  fala pode estar nos três.

  O `filter_parameters` do Phoenix cobre só a última mensagem: o `Inspect` de `Phoenix.Socket.Message` filtra
  o `payload`, inclusive o formulário codificado (`answer=...`), desde que o campo esteja na lista. A mensagem
  de um erro e os argumentos na pilha ficam de fora, e o módulo do `GenServer` é o do LiveView, então o
  `format_status` também não é nosso. Por isso, o relatório passa por aqui antes do tradutor padrão, com três
  trocas:

    * a última mensagem vira só o nome do evento, o que protege também um campo novo fora do filtro;
    * o estado vira só o módulo da tela;
    * do motivo, ficam o tipo do erro e a pilha, com a aridade no lugar dos argumentos.

  Valem dois relatórios: o de um LiveView já montado, cujo estado tem o `socket`, e o de uma queda no `mount`
  conectado, cuja última mensagem é a do join (`{Phoenix.Channel, _, _, _}`). No join, a mensagem vira só o
  tópico, e o estado, que ainda não é a tela, sai.

  O arquivo e a linha continuam no log, e são eles que importam para depurar. O resto dos relatórios segue
  sem mudança.
  """

  alias Phoenix.LiveView.Socket

  defmodule Hidden do
    @moduledoc "O que aparece no relatório no lugar do erro original, cuja mensagem pode trazer a fala."
    defexception [:kind]

    @impl true
    def message(%{kind: kind}), do: "#{inspect(kind)}, with the details hidden"
  end

  @doc "Um tradutor do `Logger`. Veja `Logger.add_translator/1`."
  def translate(
        min_level,
        level,
        :report,
        {:logger,
         %{label: {:gen_server, :terminate}, state: %{socket: %Socket{} = socket}} = report}
      ) do
    safe = %{
      report
      | last_message: last_message(report.last_message),
        state: %{view: socket.view},
        reason: reason(report.reason)
    }

    Logger.Translator.translate(min_level, level, :report, {:logger, safe})
  end

  def translate(
        min_level,
        level,
        :report,
        {:logger,
         %{label: {:gen_server, :terminate}, last_message: {Phoenix.Channel, _, _, _}} = report}
      ) do
    safe = %{
      report
      | last_message: last_message(report.last_message),
        state: :joining,
        reason: reason(report.reason)
    }

    Logger.Translator.translate(min_level, level, :report, {:logger, safe})
  end

  def translate(_min_level, _level, _kind, _message), do: :none

  @doc """
  Uma falha que o próprio código pegou, para o log, com as mesmas trocas do relatório: o tipo do erro e a
  pilha, com a aridade no lugar dos argumentos, sem a mensagem. Serve ao envio da gravação, que roda fora do
  LiveView (`FluencyLabWeb.DrillLive`) e não passa pelo tradutor.
  """
  @spec format_caught(:error | :exit | :throw, term(), Exception.stacktrace()) :: String.t()
  def format_caught(kind, reason, stack) do
    error = if kind == :error, do: Exception.normalize(:error, reason, stack), else: reason
    Exception.format(:error, hidden(error), safe_stack(stack))
  end

  defp last_message(%Phoenix.Socket.Message{event: event, payload: %{"event" => name}}) do
    %{event: event, name: name}
  end

  defp last_message(%Phoenix.Socket.Message{event: event}), do: %{event: event}

  defp last_message({Phoenix.Channel, _payload, _from, %Phoenix.Socket{topic: topic}}),
    do: %{join: topic}

  defp last_message(_message), do: :hidden

  defp reason({error, [_ | _] = stack}) when is_list(stack),
    do: {hidden(error), safe_stack(stack)}

  defp reason(reason) when is_atom(reason), do: reason
  defp reason(reason), do: hidden(reason)

  defp hidden(%{__exception__: true, __struct__: kind}), do: %Hidden{kind: kind}
  defp hidden(error) when is_atom(error), do: %Hidden{kind: error}

  defp hidden(error) when is_tuple(error) and is_atom(elem(error, 0)),
    do: %Hidden{kind: elem(error, 0)}

  defp hidden(_error), do: %Hidden{kind: :exit}

  defp safe_stack(stack) do
    Enum.map(stack, fn
      {module, function, args, location} when is_list(args) ->
        {module, function, length(args), location}

      entry ->
        entry
    end)
  end
end
