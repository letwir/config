# Windows 11 チューニング

用途ごとに独立した構成です。両方を同じマシンに順番に適用するものではありません。

| 対象 | 内容 | 入口 |
| --- | --- | --- |
| ノート PC | AC 時の低遅延とバッテリー駆動時の省電力、Wi-Fi・有線 LAN、WSL、Starship | [laptop の手順](laptop/README-ja.md)・[調整用プロンプト](laptop/prompt.md) |
| 常時稼働サーバー | ONNX・ゲーム用 PC の AC 電源プラン、Mellanox ConnectX-4 Lx、OpenSSH 復旧 | [server の適用条件と復元手順](server/README.md) |
| OpenSSH クライアント／サーバー | Windows OpenSSH の PQC、Git for Windows クライアント、ポート 90 のサーバー設定 | [SSH の手順](ssh/README-ja.md)・[English](ssh/README.md) |

ノート PC では `tuning/laptop/` を作業ディレクトリにして、PowerShell から `./Install.ps1 -DryRun` で計画を確認できます。サーバー用スクリプトは特定の実機向けの記録で、汎用インストーラーではありません。
