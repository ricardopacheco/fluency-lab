defmodule FluencyLabWeb.Dev.ThemeHTML do
  @moduledoc """
  Mostra cada token do Design System aplicado. As classes ficam escritas por inteiro porque o
  Tailwind só gera o que encontra no código-fonte.
  """
  use FluencyLabWeb, :html

  @surfaces [
    {"color-base-100", "bg-base-100"},
    {"color-base-200", "bg-base-200"},
    {"color-base-300", "bg-base-300"}
  ]

  @fills [
    {"color-primary", "color-primary-content", "bg-primary text-primary-content"},
    {"color-secondary", "color-secondary-content", "bg-secondary text-secondary-content"},
    {"color-accent", "color-accent-content", "bg-accent text-accent-content"},
    {"color-neutral", "color-neutral-content", "bg-neutral text-neutral-content"},
    {"color-info", "color-info-content", "bg-info text-info-content"},
    {"color-success", "color-success-content", "bg-success text-success-content"},
    {"color-warning", "color-warning-content", "bg-warning text-warning-content"},
    {"color-error", "color-error-content", "bg-error text-error-content"}
  ]

  # Rótulos e ícones de prototyping/design-system/components/ResultCard/preview.html e do README do DS.
  @results [
    {"result-correct", "Correct", "hero-check", "bg-result-correct text-success-content"},
    {"result-wrong", "Not quite", "hero-x-mark", "bg-result-wrong text-error-content"},
    {"result-unrecognized", "Form not recognized", "hero-question-mark-circle",
     "bg-result-unrecognized text-warning-content"},
    {"result-repeat", "Say it again", "hero-arrow-path", "bg-result-repeat text-info-content"},
    {"result-not-understood", "Not understood", "hero-speaker-x-mark",
     "bg-result-not-understood text-neutral-content"}
  ]

  # Amostras dos tokens, em prototyping/design-system/tokens.json.
  @text_styles [
    {"title-lg", "text-title-lg", "Today"},
    {"title", "text-title", "Contractions"},
    {"prompt", "text-prompt", "What do you do?"},
    {"body", "text-body", "I'm a backend developer."},
    {"body-sm", "text-body-sm", "I work as a software engineer."},
    {"label", "text-label", "Correct"},
    {"caption", "text-caption", "Synthetic voice"},
    {"ipa", "text-ipa", "/ˈɡɑːtə/ /ˈɡɒtə/"}
  ]

  # Cópia de data/content/contractions/contractions.json, só para olhar os glifos.
  @ipa_samples [
    {"gotta", "/ˈɡɑːtə/", "/ˈɡɒtə/"},
    {"gonna", "/ˈɡɑːnə/, /ɡənə/", "/ˈɡɒnə/, /ɡənə/"},
    {"what's", "/wʌts/, /wɑːts/", "/wɒts/"},
    {"can't", "/kænt/", "/kɑːnt/"},
    {"they're", "/ðer/", "/ðeə/"},
    {"I'm", "/aɪm/, /əm/", "/aɪm/"}
  ]

  # Os 36 caracteres usados nas transcrições das fichas.
  @ipa_characters "/adefhijklmnorstuvwzæðɑɒɔəɚɜɝɡɪʃʊʌˈː"

  @ipa_weights [
    {"400", "font-normal"},
    {"500", "font-medium"},
    {"600", "font-semibold"}
  ]

  @spaces [
    {"space-1", "4px", "w-space-1"},
    {"space-2", "8px", "w-space-2"},
    {"space-3", "12px", "w-space-3"},
    {"space-4", "16px", "w-space-4"},
    {"space-5", "24px", "w-space-5"},
    {"space-6", "32px", "w-space-6"},
    {"space-7", "48px", "w-space-7"}
  ]

  @radii [
    {"radius-field", "rounded-field"},
    {"radius-box", "rounded-box"},
    {"radius-selector", "rounded-selector"}
  ]

  @squares [
    {"size-touch", "44px", "size-touch"},
    {"size-record", "80px", "size-record"}
  ]

  @widths [
    {"width-nav", "256px", "w-nav"},
    {"width-side", "360px", "w-side"},
    {"width-reading", "680px", "w-reading"},
    {"width-panel", "1200px", "w-panel"}
  ]

  @breakpoints [
    {"bp-tablet", "768px", "md"},
    {"bp-desktop", "1024px", "lg"}
  ]

  def show(assigns) do
    assigns =
      Map.merge(assigns, %{
        surfaces: @surfaces,
        fills: @fills,
        results: @results,
        text_styles: @text_styles,
        ipa_samples: @ipa_samples,
        ipa_characters: @ipa_characters,
        ipa_weights: @ipa_weights,
        spaces: @spaces,
        radii: @radii,
        squares: @squares,
        widths: @widths,
        breakpoints: @breakpoints
      })

    ~H"""
    <main class="mx-auto max-w-panel px-space-4 py-space-6 md:px-space-5 lg:px-space-6 flex flex-col gap-space-6">
      <header class="flex flex-wrap items-center justify-between gap-space-4">
        <div>
          <h1 class="text-title-lg">Theme check</h1>
          <p class="text-body-sm text-base-muted">Example data</p>
        </div>
        <Layouts.theme_toggle />
      </header>

      <.check_section title="Surfaces and text">
        <div class="grid gap-space-3 md:grid-cols-3">
          <div :for={{name, class} <- @surfaces} class={["rounded-box p-space-4", class]}>
            <p class="text-label">{name}</p>
            <p class="text-body">color-base-content on this surface</p>
            <p class="text-body-sm text-base-muted">color-base-muted on this surface</p>
          </div>
        </div>
      </.check_section>

      <.check_section title="Fills">
        <div class="grid grid-cols-2 gap-space-3 lg:grid-cols-4">
          <div :for={{name, content, class} <- @fills} class={["rounded-box p-space-4", class]}>
            <p class="text-label">{name}</p>
            <p class="text-caption">{content}</p>
          </div>
        </div>
      </.check_section>

      <.check_section title="Result badges">
        <div class="flex flex-wrap gap-space-2">
          <span
            :for={{_name, label, icon, class} <- @results}
            class={[
              "inline-flex items-center gap-space-1 rounded-field px-space-2 py-0.5 text-label",
              class
            ]}
          >
            <.icon name={icon} class="size-3.5" /> {label}
          </span>
        </div>
        <ul class="text-caption text-base-muted">
          <li :for={{name, label, _icon, _class} <- @results}>{name}: {label}</li>
        </ul>
      </.check_section>

      <.check_section title="Text styles">
        <dl class="flex flex-col gap-space-3">
          <div :for={{name, class, sample} <- @text_styles}>
            <dt class="text-caption text-base-muted">{name}</dt>
            <dd class={class}>{sample}</dd>
          </div>
        </dl>
      </.check_section>

      <.check_section title="IPA">
        <table class="text-left">
          <thead class="text-label">
            <tr>
              <th class="pr-space-5">Contraction</th>
              <th class="pr-space-5">American</th>
              <th>British</th>
            </tr>
          </thead>
          <tbody>
            <tr :for={{contraction, us, uk} <- @ipa_samples}>
              <td class="pr-space-5 text-body">{contraction}</td>
              <td class="pr-space-5 text-ipa">{us}</td>
              <td class="text-ipa">{uk}</td>
            </tr>
          </tbody>
        </table>
        <div class="flex flex-col gap-space-1">
          <p class="text-caption text-base-muted">
            Every character in the contraction sheets, in each weight
          </p>
          <p :for={{weight, class} <- @ipa_weights} class={["text-ipa", class]}>
            {weight}: {@ipa_characters}
          </p>
        </div>
      </.check_section>

      <.check_section title="No italics">
        <p class="text-body-sm text-base-muted">All of these should stand upright.</p>
        <p class="text-ipa">
          <em>em /ɑ/ a</em>
          · <i>i /ɑ/ a</i>
          · <cite>cite /ɑ/ a</cite>
          · <span class="italic">italic class /ɑ/ a</span>
        </p>
      </.check_section>

      <.check_section title="Spacing">
        <div class="flex flex-col gap-space-2">
          <div :for={{name, value, class} <- @spaces} class="flex items-center gap-space-3">
            <span class="w-24 text-caption text-base-muted">{name}, {value}</span>
            <span class={["h-space-3 bg-primary", class]}></span>
          </div>
        </div>
      </.check_section>

      <.check_section title="Radius">
        <div class="flex flex-wrap gap-space-3">
          <div
            :for={{name, class} <- @radii}
            class={["bg-base-300 p-space-4 text-caption", class]}
          >
            {name}
          </div>
        </div>
      </.check_section>

      <.check_section title="Sizes">
        <div class="flex flex-wrap items-end gap-space-3">
          <div :for={{name, value, class} <- @squares} class="flex flex-col gap-space-1">
            <span class={["block rounded-field bg-primary", class]}></span>
            <span class="text-caption text-base-muted">{name}, {value}</span>
          </div>
        </div>
        <div class="flex flex-col gap-space-2 overflow-x-auto">
          <div :for={{name, value, class} <- @widths}>
            <span class="text-caption text-base-muted">{name}, {value}</span>
            <div class={["h-space-3 bg-base-300", class]}></div>
          </div>
        </div>
        <ul class="text-caption text-base-muted">
          <li :for={{name, value, prefix} <- @breakpoints}>
            {name}, {value}: Tailwind's default {prefix} breakpoint
          </li>
        </ul>
      </.check_section>

      <.check_section title="Keyboard focus">
        <p class="text-body-sm text-base-muted">
          Press Tab. Every stop should show a solid 2px outline in color-primary, 2px away.
        </p>
        <div class="flex flex-wrap items-center gap-space-3">
          <button type="button" class="btn btn-primary min-h-touch">Primary action</button>
          <button type="button" class="btn min-h-touch">Button</button>
          <a href="#focus-link" id="focus-link" class="text-secondary underline">Discreet link</a>
          <input type="text" class="input" aria-label="Text field" placeholder="Text field" />
          <input type="checkbox" class="checkbox" aria-label="Checkbox" />
        </div>
      </.check_section>
    </main>
    """
  end

  attr :title, :string, required: true
  slot :inner_block, required: true

  defp check_section(assigns) do
    ~H"""
    <section class="flex flex-col gap-space-3">
      <h2 class="text-title">{@title}</h2>
      {render_slot(@inner_block)}
    </section>
    """
  end
end
