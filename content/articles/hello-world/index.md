---
title: "Gleam と Lustre と Nix Flake で高速な個人サイトを作る"
date: 2026-03-01 00:00:00
description: "最初の記事です。"
category: "Programming"
---

## test

- 何故
  - Leme.landを使っていた。
  - denoの開発終了の発表。使い続ける事への不安。
  - Hugoへ移行
  - HTMLにGo Template を書く。
  - HTMLが書きたく無い事が解った。タグが美しく見えなかった。
  - HTMLを直接書かずに作成する方法として以前から気になっていたGleamとLusterを使う事にした。
  - SSRも検討したが、低速回線で快適に閲覧出来そうに無かった為断念。

- サブパス公開
  - repositoryのGH Pages はサブパスが割り当てられる。
  - ローカル開発サーバーはルート直下で動く。
  - `<base href="">`を使う事でHTML内のリンクや画像は相対パスを利用出来る。

- GitHub Pages 用 404.html の出力
  - blogattoは`route/index.html`を出力するがGithub Pagesだと利用してくれない。
  - simplefileを使い404.htmlを直接出力する事で解決
  - devサーバーでは使わない為、本番ビルドでのみ出力する様にした。
  - サイトマップに混入しなくなった。

- Dev Server
  - blogattoのdev serverを流用
  - gleamで済ませれる為、外部スクリプト依存を減らした
  - 飽く迄も開発環境なので`--minify`を付けず、リビルドに係る時間を削減した。

- 本番ビルドはNixで
  - 開発環境はnixで整えている
  - 再現性が有る
  - 本番ビルドが異ると不便
  - 使うしかない

GitHub Pages の <base href> の注意点

<base href="/homepage/"> を入れると、ページ内アンカーリンク（#section）もベースパス基準で解釈されるケースがある点（Lustre 側で現在のパスを付与するか、ブラウザ挙動を確認した点に触れると実務感が出ます）。

[Jump](#test)
