defmodule FluencyLab.DrillsFixtures do
  @moduledoc """
  Itens e vereditos para conduzir uma sessão sem banco nem rede, e o que os testes do drill leem do banco
  depois. O texto é só dado de teste. Os itens saem de `Item.from_pack/1`, como os do pacote, com mais de uma
  forma aceita, para dar o que mostrar.
  """

  import Ecto.Query
  import FluencyLab.AttemptsFixtures
  import FluencyLab.ContentFixtures

  alias FluencyLab.Attempts
  alias FluencyLab.Attempts.Attempt
  alias FluencyLab.Content.{Item, Rule}
  alias FluencyLab.Drills.Session
  alias FluencyLab.Judge
  alias FluencyLab.Repo
  alias FluencyLab.Settings.Values

  @pack "2026.01.01-1"

  @doc "A versão do pacote de teste."
  def pack, do: @pack

  @doc """
  O veredito que um texto digitado ganha, como se o Judge o julgasse, no pacote `pack`:

    * começa com `right` ou `She works`: certa;
    * começa com `rule`: errada pela regra fixa R-B, com o texto todo como trecho;
    * começa com `She work`: errada pela R-B, com o trecho `She work`;
    * `yes, i'm`, em qualquer caixa: errada pela regra fixa da P-CONTRACTIONS, com o texto todo;
    * começa com `wrong`, `She is` ou `He work`: errada, sem regra fixa;
    * o resto: não reconhecida.

  Com o `Speech` falso, `a|b` dá a `a` na exibição e a `b` na prova.
  """
  def scripted(said, pack) do
    cond do
      String.starts_with?(said, ["right", "She works"]) -> verdict(:certo, pack)
      String.starts_with?(said, "rule") -> rule_verdict(said, "R-B", pack)
      String.starts_with?(said, "She work") -> rule_verdict("She work", "R-B", pack)
      String.downcase(said) == "yes, i'm" -> rule_verdict(said, "P-CONTRACTIONS", pack)
      String.starts_with?(said, ["wrong", "She is", "He work"]) -> verdict(:errado, pack)
      true -> verdict(:nao_reconhecido, pack, review: [:nao_reconhecido])
    end
  end

  @doc "Uma errada pela regra fixa `rule_id`, com `span` como trecho."
  def rule_verdict(span, rule_id, pack), do: verdict(:errado, pack, hits: [hit(rule_id, span)])

  # Os limites padrão do pedido ao Judge, do contrato.
  @limits FluencyLab.JudgeContract.load()["limits"]

  @doc """
  O que o `Judge` responde a um texto, com os limites padrão do contrato (`data/contracts/judge/v1.json`): a
  resposta acima de `answer_max_chars` dá `:answer_too_long`; uma palavra acima de `word_max_chars`,
  `:answer_not_speech`; o resto, o veredito de `scripted/2`.
  """
  def judge_reply(answer, pack) do
    cond do
      String.length(answer) > @limits["answer_max_chars"] ->
        {:error, :answer_too_long}

      Enum.any?(String.split(answer), &(String.length(&1) > @limits["word_max_chars"])) ->
        {:error, :answer_not_speech}

      true ->
        {:ok, scripted(answer, pack)}
    end
  end

  @doc "Uma resposta acima do limite do `Judge`, feita de palavras curtas."
  def too_long_answer, do: String.duplicate("word ", div(@limits["answer_max_chars"], 5) + 1)

  @doc "Uma \"palavra\" acima do limite do `Judge`, que não é fala."
  def not_speech_answer, do: String.duplicate("x", @limits["word_max_chars"] + 1)

  @doc "O `Judge.Mock` respondendo por `judge_reply/2`, no pacote que a sessão mandar."
  def stub_judge do
    Mox.stub(Judge.Mock, :judge, fn _item, answer, pack -> judge_reply(answer, pack) end)
  end

  @doc "As tentativas do item, na ordem em que entraram."
  def attempts(item_id \\ "T01-001") do
    Repo.all(from a in Attempt, where: a.item_id == ^item_id, order_by: a.id)
  end

  @doc "O apoio usado no item, no dia `date`: hoje, sem ele (`Attempts.support_summary/2`)."
  def summary(item_id \\ "T01-001", date \\ Attempts.today()) do
    Attempts.support_summary(item_id, date)
  end

  @doc "As linhas de item de cada tipo, com o que a tela mostra de cada um."
  def rich_item(type, id \\ nil)

  def rich_item(:cue_pt, id) do
    Map.merge(item(:cue_pt, id || "T01-001"), %{
      "accepted" => ["I gotta get some sleep.", "I need to sleep.", "I need some sleep."],
      "rule_ids" => ["R-A"],
      "registers" => %{
        "I gotta get some sleep." => "informal",
        "I need to sleep." => "neutral",
        "I need some sleep." => "neutral"
      },
      "notes" => %{"I need some sleep." => %{"en" => "A note.", "pt" => "Uma nota."}}
    })
  end

  def rich_item(:transform, id) do
    Map.merge(item(:transform, id || "T01-002"), %{"rule_ids" => ["R-A", "R-B"]})
  end

  def rich_item(:frame, id) do
    Map.merge(item(:frame, id || "T01-003"), %{
      "structure" => ["I'm a/an [job].", "I work as a/an [job]."],
      "examples" => ["I'm a teacher.", "I work as a nurse."],
      "registers" => %{
        "I'm a developer." => "neutral",
        "I'm a teacher." => "neutral",
        "I work as a nurse." => "neutral"
      }
    })
  end

  def rich_item(:chunk, id) do
    Map.merge(item(:chunk, id || "T01-004"), %{
      "accepted" => ["Let me think about that.", "Let me think.", "Hmm, let me think."],
      "registers" => %{
        "Let me think about that." => "neutral",
        "Let me think." => "neutral",
        "Hmm, let me think." => "informal"
      },
      "notes" => %{}
    })
  end

  @doc "A regra com um resumo e um português só dela, para o teste ver qual chegou."
  def rich_rule(id) do
    Map.merge(rule(id), %{
      "title" => "Title #{id}",
      "reminder" => "reminder #{id}",
      "rule_en" => "rule_en #{id}",
      "rule_pt" => "rule_pt #{id}"
    })
  end

  @doc "O conteúdo completo de um pacote de teste, com os itens acima."
  def rich_content do
    %{
      items: [
        rich_item(:cue_pt),
        rich_item(:transform),
        rich_item(:frame),
        rich_item(:chunk)
      ],
      rules: [rich_rule("R-A"), rich_rule("R-B"), rich_rule("P-CONTRACTIONS")],
      cards: [card("I'm"), card("don't"), card("gonna")]
    }
  end

  @doc """
  Uma sessão do tipo `type`. Opções: `:repeat_requests`, `:chunk_hint_words`, `:item` (a linha do item) e
  `:history`.
  """
  def session(type, opts \\ []) do
    {:ok, {item, version}} = Item.from_pack(Keyword.get(opts, :item, rich_item(type)))

    rules =
      for row <- [rich_rule("R-A"), rich_rule("R-B")], row["id"] in version.rule_ids do
        {:ok, rule} = Rule.from_pack(row)
        rule
      end

    Session.new(%{item | current_version: version},
      values: %Values{
        points_correct: 100,
        points_self_corrected: 50,
        points_wrong: 0,
        repeat_requests: Keyword.get(opts, :repeat_requests, 3),
        chunk_hint_words: Keyword.get(opts, :chunk_hint_words, 2)
      },
      pack: pack_of(@pack),
      rules: rules,
      contractions: ["I'm", "don't", "gonna"],
      history: Keyword.get(opts, :history, %{})
    )
  end

  @doc """
  Uma gravação julgada em que as duas transcrições dão `result`, para `Session.submit/2`. Opções:
  `:proof` (o resultado da prova, para divergir), `:you`, `:hits`, `:proof_hits`, `:review`, `:proof_review`,
  `:rules` (linhas de regra) e `:self_corrected`.
  """
  def judged(result, opts \\ []) do
    %{
      verdict:
        verdict(result, @pack,
          hits: Keyword.get(opts, :hits, []),
          review: Keyword.get(opts, :review, [])
        ),
      proof_verdict:
        verdict(Keyword.get(opts, :proof, result), @pack,
          hits: Keyword.get(opts, :proof_hits, []),
          review: Keyword.get(opts, :proof_review, [])
        ),
      you: Keyword.get(opts, :you, "what the user said"),
      self_corrected: Keyword.get(opts, :self_corrected, false),
      rules:
        for row <- Keyword.get(opts, :rules, []) do
          {:ok, rule} = Rule.from_pack(row)
          rule
        end
    }
  end
end
