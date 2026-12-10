---
title: "画像の最適化"
date: 2026-03-02 00:00:00
description: "最初の記事です。"
category: "Programming"
---

- optimize-image.sh
  - 画像は容量が大きくなる事が多い。
  - 手動変換は忘れる、手間が係る。
  - shell scriptを作成し其れで変換
  - 依存関係はnixで管理
  - ファイル名を見れば変換前の画像が分る様にした
  - 変換後のファイルはgitに入れない様に
  - 毎回実行すると

- 複数の形式を用意し対応していないブラウザでも表示出来る様に

devShells.default（開発時のみ inotify-tools を追加）との役割分担。

画像変換スクリプト（optimize-images.sh）と HTML 配信の仕組み

元画像（PNG / JPG）から .generated.webp と .generated.avif を生成するフロー。

<picture> 要素で image/avif → image/webp → 元画像の順にフォールバックさせる HTML 出力。

毎回全画像を再エンコードすると CI が遅くなるため、ファイルの存在チェックやタイムスタンプ比較（-nt / newer than）で未生成・更新された画像だけを変換する工夫。

定量的な効果（ビフォー・アフターの数値）

実際の記事画像やスクリーンショットを 1 枚例に出し、「元の PNG（例: 850KB）→ WebP（例: 140KB / -83%）→ AVIF（例: 85KB / -90%）」 のように実測値を表で載せると、記事の説得力が一気に跳ね上がります。

書く時に参考になる情報・ネタ帳
pkgs.writeShellApplication のメリット（Nix 読者向け）

単なる writeShellScriptBin と違い、writeShellApplication はデフォルトで set -euo pipefail が有効になり、さらにビルド時に shellcheck による静的解析が自動で走る ため、シェルスクリプトのバグを Nix ビルド段階で防げる点は非常にウケが良いポイントです。

ImageMagick v7（magick コマンド）の品質パラメータの根拠

WebP（品質 80〜85 前後）と AVIF（品質 60〜65 前後）の視覚的劣化の少なさとファイルサイズのバランス（AVIF は WebP より低い quality 値でも同等の画質を保てる特性）に触れると、メディア最適化の知識が伝わります。
