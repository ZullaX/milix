# Milix

[English](../../README.md)

Milix é um terminal com painéis para macOS. É uma reimplementação independente do [Tilix para Linux](https://github.com/gnunn1/tilix), criada com Swift, AppKit e [SwiftTerm](https://github.com/migueldeicaza/SwiftTerm).

[Baixar para Apple Silicon](https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg) · [Baixar para Intel](https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg) · [Versões](https://github.com/ZullaX/milix/releases)

## Instalação

O Milix requer **macOS 13 ou posterior**. Abra o DMG correspondente ao seu Mac e arraste o Milix para **Aplicativos**. Se a imagem de disco ainda estiver montada na primeira abertura do aplicativo instalado, o Milix poderá ejetá-la e mover o instalador para o Lixo.

Instale a **v0.2.2 ou posterior** uma vez a partir de um DMG para ativar o Sparkle. A partir daí, use **Milix → Buscar atualizações…** ou ative a instalação automática ao encerrar o aplicativo. As versões públicas têm assinatura ad hoc. O comportamento do Gatekeeper depende dos ajustes de segurança do seu Mac. [Guia da Apple para abrir aplicativos com segurança](https://support.apple.com/pt-br/102445)

A interface inicia em inglês. Para alterá-la, abra **Milix → Preferences → Appearance → Language**, selecione **Português (Brasil)** e reinicie o Milix. Em português, a opção fica em **Milix → Preferências → Aparência → Idioma**.

## Recursos

- Divida os terminais na horizontal ou na vertical, arraste painéis e abas entre janelas e alterne entre sessões pelas abas ou miniaturas na barra lateral.
- Envie a mesma entrada a vários terminais em uma sessão e escolha quais painéis participam.
- Configure shells, fontes, paletas, transparência e grades fixas por painel. Importe ou exporte esquemas de cores do Tilix em JSON.
- Salve layouts como documentos `.tilix` e reabra-os pelo Finder ou pelo menu Arquivo.
- Abra o terminal suspenso com um atalho global ou inicie o Milix em uma pasta do Finder com **Open in Milix**.
- Pesquise no histórico de rolagem, use favoritos e colagem avançada e insira senhas das Chaves.

## Compilação e contribuições

Use Xcode e Swift 6.

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

O DMG é gravado em `dist/`. Para compilar apenas o aplicativo, use `./scripts/build_app.sh`. Consulte o [índice da documentação](../README.md) para desenvolver o Milix e o [guia de localização](../localization.md) para contribuir com traduções.

## Licença e créditos

[ZullaX](https://github.com/ZullaX) mantém o Milix para macOS. Gerald Nunn e demais colaboradores criaram o Tilix original para Linux. O Milix é distribuído sob a licença [MPL‑2.0](../../LICENSE). Veja os [créditos](../../CREDITS.md) e os [avisos dos ícones](../../Resources/AppIcon.LICENSE).
