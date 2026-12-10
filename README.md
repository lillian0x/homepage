# Homepage & Blog

Gleam + Lustre + blogatto + Tailwind CSS v4 で構築した静的ブログ・ポートフォリオ。

開発環境から画像最適化・本番ビルド・GitHub Pages へのデプロイまで Nix Flake を利用し再現可能にしている。

[https://lillian0x.github.io/homepage/](https://lillian0x.github.io/homepage/)

## 技術スタック

| レイヤー | 採用技術 | 役割 |
| --- | --- | --- |
| 言語 | **Gleam** (Erlang/BEAM) | 型安全な静的サイト生成・ビルド制御 |
| UI | **Lustre** | コンポーネントベースの静的 HTML レンダリング |
| SSG | **blogatto** | Djot, Markdown 記事パース、ルーティング、RSS / サイトマップ生成、開発サーバー |
| Styling | **Tailwind CSS v4** | ユーティリティファースト CSS と本番minify出力 |
| 画像最適化 | **ImageMagick**  | AVIF / WebP フォーマットへの自動変換 |
| 環境管理 | **Nix Flake** | 依存ツールのバージョン固定、開発シェル、単一コマンドビルド |
| Hosting | **GitHub Pages** | GitHub Actions による自動ビルド・デプロイ |

## ディレクトリ構成

```text
.
├── .github/workflows/
│   └── deploy.yml              # GitHub Pages 自動デプロイワークフロー
├── assets/                     # 静的アセット (ファビコン、404画像など) 
├── content/
│   └── articles/               # Djot, Markdown 記事と記事内画像
├── scripts/
│   └── optimize-images.sh      # AVIF / WebP 自動変換スクリプト
├── src/
│   ├── site.gleam              # 本番ビルドエントリ (blogatto.build + 404.html 生成) 
│   ├── style.css               # Tailwind CSS v4 エントリ
│   └── site/
│       ├── config.gleam        # サイト設定、レイアウト、ページテンプレート、BASE_PATH 解決
│       └── dev.gleam           # ローカル開発サーバー起動エントリ
├── flake.nix                   # 開発シェル (devShells) とビルドアプリ (apps.build) 定義
├── gleam.toml                  # Gleam プロジェクト設定・依存関係
└── treefmt.nix                 # コードフォーマッタ設定
```

## 開発手順

### 前提条件

- [Nix](https://nixos.org/download/) (Flakes 有効化済み)
- 任意: [direnv](https://direnv.net/) (ディレクトリ移動時の自動環境有効化)

### 開発環境の起動

```bash
nix develop
```

又は

```bash
direnv allow
```

### ローカル開発サーバーの起動

```bash
gleam run -m site/dev
```

起動後、`http://localhost:3000` でプレビュー出来る。`src/` や `content/` の変更を検知すると、
画像最適化・サイト再生成・Tailwind CSS コンパイルが自動実行される。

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

画像最適化・`BASE_PATH=/homepage/` での静的サイト生成・`404.html` 出力・Tailwind CSS のminifyが一括実行され、
`dist/` に成果物が出力される。

### GitHub Pages へのデプロイ

`main` ブランチへプッシュすると、`.github/workflows/deploy.yml` が自動実行される。

1. Nix 環境のセットアップ
2. `nix run .#build` による `dist/` の生成
3. `actions/upload-pages-artifact` と `actions/deploy-pages` による GitHub Pages への公開
