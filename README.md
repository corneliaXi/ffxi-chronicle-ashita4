# Chronicle para Ashita v4

Port do [Chronicle 2.3.5](https://github.com/jintawk/ffxi-chronicle), de Jintawk (BSD 3-Clause, ver `LICENSE`), do Windower
para o Ashita v4: quests, missões e Records of Eminence, com os walkthroughs da BG-wiki, nas janelas do próprio jogo.

## Instalação

1. Baixe o `chronicle-ashita4-….zip` da [última release](https://github.com/corneliaXi/ffxi-chronicle-ashita4/releases/latest)
   e extraia a pasta `chronicle` em `Ashita/addons/`, de modo que exista `Ashita/addons/chronicle/chronicle.lua`.
2. No jogo: `/addon load chronicle`
3. Troque de área uma vez: é quando o servidor envia o log de quests.

`/cr` mostra ou esconde a janela, `/cr help` lista os comandos. São os do original, com `/cr` no lugar de `//cr`.

## Onde ficam os seus dados

`Ashita/config/addons/chronicle/`: configurações por personagem, posição da janela e progresso. Atualizar a pasta do addon não
apaga nada disso. As imagens baixadas da BG-wiki ficam em `addons/chronicle/data/pics/`.

## O que foi mudado

| Arquivo | O quê |
|---|---|
| `chronicle.lua`, `ashita/` | Novos: a API do Windower que o addon usa, feita sobre a do Ashita |
| `libs/LuaCore.dll` | Nova, código em `ashita/src/`: a `_chronicle.dll` procura as funções do Lua numa DLL com esse nome, e o Ashita não as exporta |
| `core/main.lua` | O `chronicle.lua` original; só textos (`//cr` virou `/cr`) |
| `core/nui.lua`, `ui/screens/settings.lua` | Uma linha cada: a escala do mouse e um texto |
| `test/` | Os testes carregam `core/main.lua` e acompanham as mudanças acima |

O resto, inclusive `libs/_chronicle.dll`, é o original sem alteração.

## Se algo não funcionar

`/cr status` diz se o desenho, o teclado e o controle foram encontrados no jogo, e o motivo quando não. Erros aparecem uma vez
no chat e completos no console do Ashita. Não relate problemas deste port no repositório original: o autor não o fez.

## Créditos e licença

- **Chronicle:** de [Jintawk](https://github.com/jintawk/ffxi-chronicle), BSD 3-Clause. O port segue a mesma licença, em `LICENSE`.
- **Desenho na tela:** [nui](https://github.com/jintawk/nui), também de Jintawk, BSD 3-Clause, dentro da `libs/_chronicle.dll`. O
  código dessa DLL está em `plugin/`.
- **Textos e imagens dos walkthroughs:** dos colaboradores da [BG-wiki](https://www.bg-wiki.com). As imagens não vêm no
  repositório: cada página baixa as suas na primeira vez que as mostra.
- **`certs/cacert.pem`:** lista de certificados da Mozilla, extraída pelo [projeto curl](https://curl.se/docs/caextract.html),
  Mozilla Public License 2.0.

Final Fantasy XI é marca da Square Enix. Este projeto não é afiliado à Square Enix nem endossado por ela.
