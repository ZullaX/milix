# Milix

[English](../../README.md)

Milixは、画面を複数のペインに分割できるmacOS用ターミナルです。[Linux向けのTilix](https://github.com/gnunn1/tilix)をSwift、AppKit、[SwiftTerm](https://github.com/migueldeicaza/SwiftTerm)で独自に再実装しています。

[Appleシリコン版をダウンロード](https://github.com/ZullaX/milix/releases/latest/download/Milix-arm64.dmg) · [Intel版をダウンロード](https://github.com/ZullaX/milix/releases/latest/download/Milix-x86_64.dmg) · [リリース一覧](https://github.com/ZullaX/milix/releases)

## インストール

**macOS 13以降**が必要です。Macに合ったDMGを開き、Milixを**アプリケーション**フォルダへドラッグしてください。インストール後の初回起動時にディスクイメージがマウントされていれば、Milixから取り出してインストーラをゴミ箱に移動できます。

Sparkleを有効にするには、**v0.2.2以降**を一度DMGからインストールしてください。以降は**Milix → アップデートを確認…**を選ぶか、終了時の自動インストールを有効にできます。公開ビルドはアドホック署名されています。Gatekeeperの動作はお使いのMacのセキュリティ設定によって異なります。[アプリを安全に開く方法（Apple）](https://support.apple.com/ja-jp/102445)

インターフェイスの初期言語は英語です。**Milix → Preferences → Appearance → Language**で**日本語**を選び、Milixを再起動してください。日本語では**Milix → 設定 → 外観 → 言語**にあります。

## 主な機能

- ターミナルを上下または左右に分割し、ペインやタブをウインドウ間でドラッグできます。セッションの切り替えにはタブまたはサイドバーのサムネールを使えます。
- 同じセッション内の複数のペインに同時入力できます。対象はペインごとに切り替えられます。
- シェル、フォント、配色、透過、ペインごとのグリッド固定を設定できます。Tilixの配色をJSONで読み込み・書き出しできます。
- レイアウトを `.tilix` 書類として保存し、Finderや「ファイル」メニューから再び開けます。
- グローバルショートカットでドロップダウンターミナルを開いたり、Finderのフォルダで **Open in Milix** から起動したりできます。
- スクロール履歴の検索、ブックマーク、詳細ペースト、キーチェーンのパスワード挿入に対応しています。

## ビルドと開発への参加

XcodeとSwift 6を使用します。

```bash
git clone https://github.com/ZullaX/milix.git
cd milix
swift run Milix
swift test
./scripts/build_dmg.sh
```

DMGは `dist/` に出力されます。アプリのみをビルドするには `./scripts/build_app.sh` を使用してください。開発については[ドキュメント一覧](../README.md)、翻訳への参加については[ローカリゼーションガイド](../localization.md)をご覧ください。

## ライセンスとクレジット

macOS用Milixは[ZullaX](https://github.com/ZullaX)がメンテナンスしています。Linux用のオリジナルのTilixはGerald Nunnとコントリビュータが作成しました。Milixは[MPL‑2.0](../../LICENSE)で配布されています。[クレジット](../../CREDITS.md)と[アイコンのライセンス表記](../../Resources/AppIcon.LICENSE)もご覧ください。
