# Homepage & Blog

Gleam + Lustre + blogatto + Tailwind CSS v4 で構築した静的ブログ・ポートフォリオです。
開発環境から画像最適化・本番ビルド・GitHub Pages へのデプロイまでを Nix Flake で再現可能に統合しています。

## 技術スタック

| レイヤー | 採用技術 | 役割 |
| --- | --- | --- |
| 言語 / ランタイム | **Gleam** (Erlang/BEAM) | 型安全な静的サイト生成・ビルド制御 |
| HTML / UI | **Lustre** | コンポーネントベースの静的 HTML レンダリング |
| 静的サイトジェネレータ | **blogatto** | Djot 記事パース、ルーティング、RSS / サイトマップ生成、開発サーバー |
| スタイリング | **Tailwind CSS v4** | ユーティリティファースト CSS と本番minify出力 |
| 画像最適化 | **ImageMagick**  | AVIF / WebP フォーマットへの自動変換 |
| 環境管理 / CI | **Nix Flake** | 依存ツールのバージョン固定、開発シェル、単一コマンドビルド |
| ホスティング | **GitHub Pages** | GitHub Actions による自動ビルド・デプロイ |

## ディレクトリ構成

```bash
.
├── .github/workflows/
│   └── deploy.yml              # GitHub Pages 自動デプロイワークフロー
├── assets/                     # 静的アセット (ファビコン、404画像など) 
├── content/
│   └── articles/               # Markdown 記事と記事内画像
├── scripts/
│   └── optimize-images.sh      # PNG/JPG から .generated.avif / .generated.webp を生成
├── src/
│   ├── site.gleam          # 本番ビルドエントリポイント (blogatto.build + 404.html 生成) 
│   ├── style.css               # Tailwind CSS v4 エントリポイント
│   └── site/
│       ├── config.gleam        # サイト設定、レイアウト、ページテンプレート、BASE_PATH 解決
│       └── dev.gleam           # ローカル開発サーバー起動エントリポイント
├── flake.nix                   # 開発シェル (devShells) とビルドアプリ (apps.build) 定義
├── gleam.toml                  # Gleam プロジェクト設定・依存関係
└── treefmt.nix                 # コードフォーマッタ設定

```

## 主な設計ポイント

### サブパス公開とローカル開発の完全一致 (`<base href>` + `BASE_PATH`) 

GitHub Pages のプロジェクトサイト (`https://lillian0x.github.io/homepage/`) とローカル開発サーバー (`http://localhost:3000/`) のパス差異を吸収するため、HTML の `<head>` に `<base href="...">` を動的注入しています。
環境変数 `BASE_PATH` (デフォルト `/`、本番ビルド時は `/homepage/`) を切り替えるだけで、すべての相対リンク・アセット・画像を書き換えなしで解決します。


### 自動画像最適化パイプライン

`scripts/optimize-images.sh` が `assets/` と `content/articles/` 内の元画像を検出し、未生成または更新された画像のみを `magick` で `.generated.webp` (品質 82) と `.generated.avif` (品質 65) に変換します。
HTML 側では `<picture>` 要素で AVIF → WebP → 元画像の順にフォールバック配信します。


### GitHub Pages 用 `404.html` の直接出力
`blogatto.build` 完了後、`homepage.gleam` 内で `config.not_found_page()` を `dist/404.html` として直接書き出すことで、GitHub Pages のカスタム 404 ページとして認識させています。


### 宣言的なビルド環境 (Nix Flake)
`flake.nix` の `apps.build (writeShellApplication)`で本番ビルドに必要な `runtimeInputs` を、`devShells.default` でファイル監視用の `inotify-tools` を含めた開発パッケージを管理し、ローカルと CI (`nix run .#build`)の再現性を担保しています。



## 開発手順

### 前提条件

* [Nix](https://nixos.org/download/) (Flakes 有効化済み) 
* 任意: [direnv](https://direnv.net/) (ディレクトリ移動時の自動環境有効化) 

### 1. 開発環境の起動

```bash
nix develop
```
又は

```bash
direnv allow
```

### 2. ローカル開発サーバーの起動

```bash
gleam run -m site/dev
```

起動後、`http://localhost:3000` でプレビューできます。`src/` や `content/` の変更を検知すると、画像最適化・サイト再生成・Tailwind CSS コンパイルが自動実行されます。

### 3. コードフォーマット・静的解析

```bash
nix fmt          # treefmt による一括フォーマット
nix flake check  # pre-commit フック (deadnix / フォーマット検証) の実行

```

## ビルド・デプロイ

### ローカルでの本番ビルド検証

```bash
nix run .#build

```

画像最適化・`BASE_PATH=/homepage/` での静的サイト生成・`404.html` 出力・Tailwind CSS のminifyが一括実行され、`dist/` に成果物が出力されます。

### GitHub Pages へのデプロイ

`main` ブランチへプッシュすると、`.github/workflows/deploy.yml` が自動実行されます。

1. Nix 環境のセットアップとキャッシュ復元
2. `nix run .#build` による `dist/` の生成
3. `actions/upload-pages-artifact` と `actions/deploy-pages` による GitHub Pages への公開
