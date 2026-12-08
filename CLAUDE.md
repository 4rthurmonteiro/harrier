# Harrier: contexto para o Claude Code

Este arquivo resume o que foi decidido no chat do claude.ai em 07/12/2026, antes do repositório existir. Leia antes de começar.

## O que é

Ferramenta open-source (MIT), irmã do Kestrel (github.com/4rthurmonteiro/kestrel). Roda uma vez por dia, junta oportunidades de receita de várias fontes e manda por email só as que valem a pena, com nota e motivo. O foco é achar oportunidades boas, seja qual for o regime: vaga internacional em USD ou EUR, vaga no Brasil CLT ou PJ, freela, consultoria (Sebrae, licitações) e edital de fomento.

Objetivo: ninguém precisar garimpar vagas todo dia.

## Decisões já tomadas

- Linguagem: Dart sempre. Monorepo com Melos, no mesmo desenho do Kestrel.
- Entrega: digest por email (Gmail), um por dia, no máximo 10 itens, sem email em dia vazio.
- Open-source e vitrine para consultorias, como o Kestrel.
- Editais e consultorias entram, não só vagas.
- Roda num cron em um servidor próprio; GitHub Actions é plano B.
- Logo pronta em `assets/`: mascote gavião-tesoura no mesmo estilo do Kestrel, tile verde com linhas de campo.

## Critérios padrão (perfil inicial)

- Remoto de preferência (modelo de trabalho configurável no YAML).
- Regimes aceitos: contractor internacional em USD ou EUR, CLT, PJ, freela e contrato curto. No Brasil vale BRL (vagas CLT/PJ, editais e consultorias).
- Perfil Staff/Lead Flutter, mas buscar também AI-native (Agentic Engineer, AI-Native Software Engineer), AI Engineer, Forward Deployed Engineer, produtividade de dev, IoT/edge e mobile em geral. Títulos e palavras-chave da descrição em `criteria.example.yaml`.
- Aceita part-time.
- Base no Brasil.

## Pacotes planejados

| Pacote | Responsabilidade |
| --- | --- |
| harrier_core | Modelo Opportunity (tipo, fonte, regime de contratação, modelo de trabalho, moeda, valor, prazo, link, hash), regras de filtro, interface Source |
| harrier_sources | Um conector por fonte |
| harrier_scoring | Nota com LLM a partir do currículo base e de um YAML de critérios |
| harrier_store | SQLite (pacote sqlite3) com histórico e status |
| harrier_digest | HTML do email e envio pela API do Gmail |
| harrier_cli | Comandos run, digest, mark, sources |

Critérios num YAML versionado; segredos só em variáveis de ambiente.

## Fontes e fases

Ver o README (tabela de fontes e roadmap). As APIs de job boards (RemoteOK, Remotive, Himalayas) foram listadas sem verificação: confirmar na Fase 1. O PNCP tem API de consultas pública sem cadastro (https://pncp.gov.br/api/consulta). Upwork desligou o RSS; só entra via alerta por email. Vagas CLT/PJ: boards brasileiros (Gupy, Programathor, Remotar e outros, APIs a confirmar) e alertas do LinkedIn por email.

## Decisões em aberto

- Qual LLM dá a nota: API paga ou modelo local no servidor
- Nota de corte inicial (sugestão: 60)
- Empresas vigiadas no Greenhouse, Lever e Ashby
- UFs do Sebrae além de Alagoas
- Valor mínimo por hora ou projeto para freelas
- Salário mínimo para CLT e valor mínimo mensal para PJ
- Aceitar híbrido ou presencial em alguma cidade, ou só remoto

## Primeira tarefa sugerida

Commit inicial com README, logo e este arquivo; depois abrir as milestones (uma por fase) e as issues da Fase 1 no GitHub.

Textos públicos (README, docs, posts) sem travessões.
