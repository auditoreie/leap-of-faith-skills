# Origem e licenças

Os scripts em `scripts/` vêm da skill **the-judge** v1.4.0, do catálogo Tech Leads Club.
`review_gate.py` e `post_review.py` são cópias sem alteração; `scan_bypasses.py` foi alterado aqui:

- Repositório: https://github.com/tech-leads-club/agent-skills
- Skill: `packages/skills-catalog/skills/(quality)/the-judge`
- Autor da skill: Felipe Rodrigues (https://github.com/felipfr)
- Código (`scripts/*.py`): MIT, Copyright (c) 2026 Tech Leads Club (texto abaixo)
- Conteúdo da skill upstream (`SKILL.md` e `references/`): CC-BY-4.0
  (https://creativecommons.org/licenses/by/4.0/), conforme a nota de dupla licença do upstream

sha256 no upstream (branch `main` em 2026-10-22):

| Arquivo | sha256 |
|---|---|
| `scripts/scan_bypasses.py` | `5593c047757a29ea1b9f2d9b4e61e8c88f5709cfafdcb47112c7ab79b1e7aa62` |
| `scripts/review_gate.py` | `279f0a119907c6a0a178d2be7cb8b3f1a5642f99a83fc4008c92bfbf3faf486d` |
| `scripts/post_review.py` | `dbf2ea0d0de802a6ca4f46fde252852ce1d3b5eacd0d90898b5b08b77f3130ae` |

O que mudou em relação ao upstream: `scan_bypasses.py` ganhou a categoria `agent-config` e passou a
ler o cabeçalho do diff pela contagem do hunk (arquivo apagado, renomeado, vazio ou com acento); as
outras categorias seguem iguais. `test_scan_bypasses.py` é novo. `SKILL.md` e `references/` foram
reescritos em português para o fluxo deste repositório (gate do próprio repo primeiro, achados via
`code-review` ou agente leve, publicação só com autorização, regras do `CLAUDE.md` do projeto como blocker). O contrato do
`findings.json`, a tabela de severidades, as regras de texto do gate, a voz dos comentários e o
contrato de convergência seguem o desenho do upstream. `templates/findings.exemplo.json` e este
aviso são novos.

## Regra "duas pelo mesmo motivo"

O trecho da seção "Rodadas" sobre reprovação repetida adapta a skill
**principle-attack-the-premise**, do plugin pstack:

- Fonte: https://github.com/cursor/plugins/blob/559923e0c8236ab1ca43d0ccf56a634248053548/pstack/skills/principle-attack-the-premise/SKILL.md
- Licença: MIT, Copyright (c) 2026 Lauren Tan (texto abaixo)

A ideia de tratar arquivo de agente e de editor como superfície de ataque é de Fabio Akita
(https://github.com/akitaonrails/my-skills); nenhum texto foi copiado.

Este aviso acompanha qualquer redistribuição desta pasta.

## MIT License

Copyright (c) 2026 Tech Leads Club (scripts)
Copyright (c) 2026 Lauren Tan (principle-attack-the-premise)

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
