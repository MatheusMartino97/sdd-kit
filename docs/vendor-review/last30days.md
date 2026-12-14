# last30days — nota de leitura

- URL: https://github.com/mvanhorn/last30days-skill
- Repo confirmado: `mvanhorn/last30days-skill`, não é fork, plugin `last30days` v4.10.0, marketplace `last30days-skill`. Licença conferida por `gh api`.
- Ref: `5a014cefb19d0078a3e30d5a921b368126744490` (registro 13.4)
- Licença: MIT, `LICENSE` na raiz (Copyright (c) 2026 Matt Van Horn)
- Lido em 2026-12-14:
  - `.claude-plugin/{marketplace.json,plugin.json,hooks.json}` e `CLAUDE.md`;
  - `skills/last30days/SKILL.md`, em especial "Security & Permissions";
  - `skills/last30days/references/{runtime.md,setup-wizard.md}` (trechos de instalação e checagem de clone);
  - `skills/last30days/scripts/capture_brief_hook.py`;
  - `skills/last30days/scripts/lib/{brief_capture.py,hosted.py,html_publish.py,github.py,hook_installer.py}`;
  - busca de variáveis de ambiente e hosts em `skills/last30days/scripts/` (145 módulos).
- Canal proposto: I. U3 opcional. Passo 6.

## O que a leitura encontrou

1. O plugin liga um hook `Stop` global (`capture_brief_hook.py`). Ele roda depois de cada turno, em toda sessão onde o plugin está ativo. Lê até 256 KB do fim do transcript e grava briefs em `~/Documents/Last30Days` (`LAST30DAYS_AUTO_CAPTURE=off` desliga).
2. Motor Python de cerca de 290 KB mais 145 módulos, em Python 3.12. O setup manda instalar por fora: `brew`, `pip install yt-dlp`, `npm install -g @xai-official/grok`. Também grava `~/.config/last30days/.env`.
3. Rede: mais de 30 destinos. Entre eles:
   - fontes sociais: Reddit, X (`api.x.com`, `api.x.ai`, `xquik.com`), TikTok e Instagram via ScrapeCreators, YouTube via `yt-dlp`, HN Algolia, Polymarket, Bluesky, Threads, Truth Social;
   - outras fontes e buscas: GitHub, Stocktwits, Wikidata, USPTO, Brave, Serper, Exa, Parallel, Perplexity, OpenRouter, OpenAI, Gemini, Groq, `r.jina.ai`, DuckDuckGo;
   - dados de pessoas: Deepline e treg (nome e empregador ou LinkedIn da pessoa, com crédito pago);
   - publicação opcional em `api.ht-ml.app` (página pública);
   - motor hospedado opcional via `LAST30DAYS_API_BASE`.
4. Chaves lidas, todas opcionais:
   - `SCRAPECREATORS_API_KEY`, `XAI_API_KEY`, `X_BEARER_TOKEN`, `AUTH_TOKEN`/`CT0` (cookies do X), `EXA_API_KEY`, `SERPER_API_KEY`;
   - `PERPLEXITY_API_KEY`, `BRAVE_API_KEY`, `TREG_API_KEY`, `PARALLEL_API_KEY`, `XQUIK_API_KEY`, `OPENAI_API_KEY`;
   - `OPENROUTER_API_KEY`, `LAST30DAYS_API_KEY`, `GITHUB_TOKEN`, `TRUTHSOCIAL_TOKEN`, `GEMINI_API_KEY`/`GOOGLE_API_KEY`, `DEEPLINE_API_KEY`;
   - `BRIGHTDATA_API_KEY`, `GROQ_API_KEY`, `APIFY_API_TOKEN`, `BSKY_APP_PASSWORD`, `REDDIT_SESSION_COOKIE`.
   Sem `GITHUB_TOKEN`, usa `gh auth token`.
5. Lê cookies do navegador (Chrome, Safari; módulos `chrome_cookies`, `cookie_extract`, `agentcookie`) com consentimento pedido pelo modelo.
6. Instrução que anula a fixação: o "stale-clone self-check" de `runtime.md` manda o agente trocar para uma versão mais nova em `~/.claude/plugins/cache/last30days-skill/` quando achar uma.
7. A `SKILL.md` impõe "LAWs" de formato e manda ler referências inteiras antes de agir. Instruções fortes, mas declaradas; nada escondido.

## Veredicto

Rejeitar na v1. O hook global lê transcrições de toda sessão. O plugin lê cookies e manda dados de pessoas a terceiros pagos. A instrução de trocar de versão derruba a fixação. E o motor é grande demais para reler a cada versão.

A U3 ("o que se fala do problema") usa a busca web do host. Se o mantenedor quiser o last30days, instala à mão, no nível do usuário, fora do kit, com `LAST30DAYS_AUTO_CAPTURE=off`. Sem entrada no marketplace do kit.
