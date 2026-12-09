# farm2 印刷エージェント（Phase4・Phase5）

Raspberry Pi が farm2 の印刷APIからジョブを取得する、Python 3.13用のワンショットコマンドです。
Railsのファイルを参照せず、このディレクトリだけで動きます。
初期状態は **TEST_MODE=1（実際には印刷しない）** です。

## 処理と二重印刷防止

1. `STATE_DIR/agent.lock` を `fcntl.flock` で排他ロック。取得できなければ正常終了。
2. 保存済みの結果を先に再送。通信失敗や401が残る場合は、新しいジョブを取得せず終了。
3. `claim → PDF取得 → lpコマンド組み立て → 結果保存 → 結果報告` を、最大5件実行。
   claimが204なら終了します。通信エラー時に同じclaimを自動再送しません。
4. 一時PDFを削除して終了。前回異常終了時のPDFも、次回ロック取得後に削除し、再印刷しません。

テストモードでは `lp` を実行せず、`failed` と「テストモードのため印刷していません: lp …」を報告します。
テストでもRails側の実ジョブを消費し、失敗状態にするため、確認用の指示を登録してください。

`TEST_MODE=0` の実行経路も用意しています。`lp` へ部数・media・sidesを渡し、
成功時はCUPSジョブ番号を `submitted` として報告します。**CUPSへの投入成功は、物理的な印刷完了を意味しません。**
コマンドは引数リストで実行し、シェルを使いません。出力解析のため `LC_ALL=C` を設定します。
`lp` に渡す環境変数は `PATH` と `LC_ALL` のみで、APIトークンなどは継承しません。
親プロセスに `PATH` が未設定の場合は、OSの標準検索パスを使います。
`lp` の実行上限は60秒です。

結果は、初回の報告前に `result-<id>.json` へ原子的に保存し、ファイルとディレクトリをfsyncします。
報告が失敗した場合、次回起動では **同じ結果だけを再送** します。`lp` は再実行しません。
結果報告が200なら保存結果を削除し、403・404・409・422でもログを残して削除します。
401は停止し、通信エラー・5xx・その他の応答は保存結果を保持します。
PDF取得の403・404・409は報告せずスキップ、その他の取得失敗や不正PDFは `failed` として報告します。
PDFは `application/pdf`・先頭の `%PDF-`・最大5MiBを確認します。

`lp` のタイムアウト・シグナル終了・成功したがジョブ番号を取得できない場合は、投入成否不明として
**結果報告も自動再印刷もしません**。サーバー側でタイムアウト後に「要確認」となり、
人が確認して必要なら新しい印刷指示を登録する運用です。
これはIssueの「ジョブ番号を読めなければfailed」より、追加指示の「投入成否不明時の安全性」を優先した扱いです。
`lp` が起動できない場合や、正の非0終了コードで失敗した場合は `failed` を報告します。

保存結果が壊れている、または保存時とAPIのURLが異なる場合は、ファイルを残して停止します。
管理者がサーバーの履歴と照合してください。保存済みジョブを印刷し直す機能はありません。
結果の保存自体に失敗した場合も再投入せず停止し、サーバー側の「要確認」で対処します。

## 開発環境でのテスト

リポジトリ直下で実行します。ホスト側にPythonを入れる必要はありません。

```sh
docker compose --profile printer-agent run --rm --no-deps printer-agent-test
```

Python 3.13の公式イメージで依存をインストールしてpytestを実行します。
初回はイメージ・パッケージの取得にネットワークが必要です。
このサービスは `profiles: ["printer-agent"]` があり、通常の `docker compose up` では起動しません。
DB・Rails・CUPS・APIトークンはテストに不要です。HTTPと `subprocess.run` はモックします。
Rails用Dockerfile・Rails側APIは変更していません。
`.dockerignore` で `printer_agent/` を除外し、Railsイメージにコピーしないようにしています。

Python 3.13がある環境では、このディレクトリだけでテストできます。

```sh
cd printer_agent
python3.13 -m venv .venv
.venv/bin/python -m pip install -r requirements-dev.txt
.venv/bin/python -m pytest
```

実行結果と検証範囲は下記「検証結果」に記載します。
GitHub Actionsの `.github/workflows/ci.yml` でも、pushとpull request時に
独立した `Python printer agent` ジョブでPython 3.13のpytestを実行します。
CIではDockerを使わず、`requirements-dev.txt` の依存をインストールします。
pipのキャッシュは実行用・テスト用の両requirementsファイルをキーにします。
既存のRailsテストジョブは変更していません。DB・プリンター・認証トークンも不要です。

## Raspberry Piへの配置

対象環境: Raspberry Pi 5 / Debian 13（Trixie）/ Python 3.13.5。
以下は実機で使用中の `develop` へマージされた後の例です。別ブランチで検証する場合は、
そのブランチをリモートへpushした後、最後の `develop` を対象ブランチ名に置き換えてください。

```sh
git clone --filter=blob:none --no-checkout https://github.com/Hiroyuki-Adachi/farm2.git
cd farm2
git sparse-checkout set --cone printer_agent
git checkout develop
cd printer_agent
python3.13 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
```

venv作成ができない場合は、OSの `python3-venv` パッケージを導入してください。
実行時の外部Python依存は `requests` のみです。pytestとresponsesは `requirements-dev.txt` に分けています。
coneモードではルート直下のファイルも取得されますが、エージェントはそれらを使用しません。

### 設定

トークンはfarm2の「管理」→「管理情報変更」→「連携」→「印刷エージェント」で発行します。
発行時に一度だけ表示されます。環境ファイルはリポジトリの外に作成してください。
以下は環境ファイルの例で、実際のトークンは含みません。

```sh
# /etc/farm2-printer-agent.env
FARM2_API_BASE_URL='https://shimo-dekisu.farm/farm2'
FARM2_PRINTER_TOKEN='ここに発行したトークンを設定'
CUPS_QUEUE='Canon_LBP244_Direct'
TEST_MODE=1
STATE_DIR='/var/lib/farm2-printer-agent'
HTTP_TIMEOUT=30
MAX_JOBS_PER_RUN=5
```

| 変数 | 必須 | 既定値 / 意味 |
| --- | --- | --- |
| `FARM2_API_BASE_URL` | 必須 | HTTPSのfarm2 URLのみ許可。末尾の `/` は任意。HTTPはローカル接続でも拒否 |
| `FARM2_PRINTER_TOKEN` | 必須 | 組織のBearerトークン |
| `CUPS_QUEUE` | | `Canon_LBP244_Direct` |
| `TEST_MODE` | | `1`。`0` のみ実行モード。その他の値は設定エラー |
| `STATE_DIR` | | `/var/lib/farm2-printer-agent`。専用の絶対パス |
| `HTTP_TIMEOUT` | | `30`。HTTPの接続・読み取りタイムアウト秒数（正の数） |
| `MAX_JOBS_PER_RUN` | | `5`。1回で確保する上限（正の整数） |

実行ユーザーが環境ファイルを読み、状態ディレクトリへ書き込めるようにします。
次は実行するユーザーで設定する例です。

```sh
sudo install -d -m 700 -o "$(id -un)" -g "$(id -gn)" /var/lib/farm2-printer-agent
sudo install -m 600 -o "$(id -un)" -g "$(id -gn)" /dev/null /etc/farm2-printer-agent.env
sudoedit /etc/farm2-printer-agent.env
```

`install` による環境ファイル作成は初回のみ行ってください（再実行すると既存内容を空にします）。
状態ディレクトリは起動時に700、ロックと結果ファイルと一時PDFは600にします。
結果ファイルにはclaim_tokenを含むため、アクセス権を保持してください。
同じエージェントを起動する際は、同じ `STATE_DIR` を使ってください。

### 手動実行（テストモード）

エージェントは環境変数を読みます。環境ファイルは次のようにシェルで読み込んでexportします。
信頼できる管理者が作成した環境ファイルを使ってください。

```sh
cd /path/to/farm2/printer_agent
(
  set -a
  . /etc/farm2-printer-agent.env
  set +a
  export TEST_MODE=1
  .venv/bin/python agent.py
)
```

標準出力は1行1イベントのJSONです。ジョブID・用紙名・部数・コマンド・結果を記録し、
Bearerトークンとclaim_tokenは出力しません。HTTPリダイレクトには追従しません。
終了コードは、処理完了・ジョブなし・多重起動時は0、設定不正・認証失敗・通信失敗・状態保存失敗などは1です。
個別ジョブの失敗・要確認はログとRails画面で確認してください。

印刷完了の推定に `job-media-sheets-completed` は使用しません。

## systemdでの定期実行（Phase5）

実機への適用は手動です。マージやファイルのコピーでは起動しません。
既存の配置先・`.venv`・実行ユーザー・`/etc/farm2-printer-agent.env`・
`/var/lib/farm2-printer-agent` をそのまま使います。別の状態ディレクトリを作ったり、
保存済みの結果・ロックファイルを削除したりしないでください。
既存のcronや別timerによる定期実行がある場合は、先に停止してください。

serviceは `Type=oneshot`、timerは起動後30秒と**前回終了から約30秒後**に実行します。
実行時間が長ければ、その分だけ次の開始も遅くなります。
同じserviceが実行中ならsystemdは重ねて起動しません。
手動実行との排他には既存の `STATE_DIR/agent.lock` も使います。
`Wants=cups.service` と `After=cups.service` でCUPSの起動を要求し、その起動処理を待ちます。
CUPSの起動に失敗しても、保存済み結果のAPIへの再送を妨げないよう `Requires=` にはしていません。
その場合の印刷投入失敗は既存のエージェントの処理に従って報告します。
起動時のネットワーク待機を設定していますが、APIが利用できない場合は失敗を記録し、
次回のtimerで再試行します。`Restart=no` で即時再起動はしません。
複数件の処理を途中で切らないよう `TimeoutStartSec=infinity` としています。

### インストール（起動しない）

以下は既存の実行ユーザーで、リポジトリ直下から行います。
`/path/to/farm2` を実際の絶対パスに置き換えてください。
この手順は環境ファイルや状態を初期化しません。

```sh
cd /path/to/farm2
sudo install -m 644 printer_agent/systemd/farm2-printer-agent.service /etc/systemd/system/
sudo install -m 644 printer_agent/systemd/farm2-printer-agent.timer /etc/systemd/system/
sudoedit /etc/systemd/system/farm2-printer-agent.service
```

serviceの `User=CHANGE_ME` を既存の実行ユーザー名に、`WorkingDirectory` と
`ExecStart` の `/path/to/farm2` を実際の配置先に変更します。
既存venvのPythonを直接使うため、activateは不要です。rootでは実行しません。
同じユーザーでvenv・コードを読み取り、状態ディレクトリへ書き込み、CUPSを利用できることを確認します。
環境ファイルはsystemdが読み込みます（既存の600を維持）。
`STATE_DIR=/var/lib/farm2-printer-agent` が手動実行時と同じことも確認してください。

配布serviceの `ExecStart` は `/usr/bin/env TEST_MODE=1` を指定しているため、
既存の環境ファイルが `TEST_MODE=0` でもテストモードになります。
ただし**テストモードも実ジョブを取得してfailedにする**ため、確認用ジョブだけで実施してください。
更新・再導入時は、以前作成した実印刷用drop-inが残っていないか `systemctl cat` で確認します。

```sh
sudo systemd-analyze verify /etc/systemd/system/farm2-printer-agent.service /etc/systemd/system/farm2-printer-agent.timer
sudo systemctl daemon-reload
sudo systemctl cat farm2-printer-agent.service
lpstat -p Canon_LBP244_Direct
```

ここまでではtimerを有効化しません。既存の実印刷ジョブが待機していないことをRails画面で確認し、
専用の確認用ジョブを登録してから、まずserviceを1回だけ実行します。

```sh
sudo systemctl start farm2-printer-agent.service
sudo journalctl -u farm2-printer-agent.service -n 100 --no-pager
```

ログとRailsの結果報告で「テストモードのため印刷していません」を確認します。
`systemctl start` はワンショット処理の終了まで待ちます。
設定不備・認証エラー・状態保存エラーがある場合は解消してから進みます。

### 実機で確認後に有効化

テストモードで約30秒ごとの受付とログを確認する場合は、次を実行します。
起動後30秒を過ぎていれば、timer開始直後にserviceが動く場合があります。

```sh
sudo systemctl enable --now farm2-printer-agent.timer
sudo systemctl list-timers --all farm2-printer-agent.timer
```

実印刷へ切り替える場合は、まず下記「停止」の手順で停止し、
`sudo systemctl edit farm2-printer-agent.service` で次のdrop-inを作ります。
パスはインストール時と同じ実際の絶対パスに置き換えます。
これは環境ファイルの値にかかわらず、実印刷を明示的に許可する設定です。

```ini
[Service]
ExecStart=
ExecStart=/usr/bin/env TEST_MODE=0 /path/to/farm2/printer_agent/.venv/bin/python -u /path/to/farm2/printer_agent/agent.py
```

```sh
sudo systemctl daemon-reload
sudo systemctl cat farm2-printer-agent.service
sudo systemctl start farm2-printer-agent.service
sudo journalctl -u farm2-printer-agent.service -n 100 --no-pager
```

専用テストジョブのCUPSジョブID、Railsの「投入済」、実際の出力を照合します。
確認できてから `sudo systemctl enable --now farm2-printer-agent.timer` を実行します。
テストモードへ戻す場合は、停止後に同じdrop-inの `TEST_MODE=0` を `TEST_MODE=1` に変更し、
`daemon-reload` と `systemctl cat` で反映を確認してから再開してください。

### 停止・状態・ログ

```sh
sudo systemctl disable --now farm2-printer-agent.timer
systemctl is-active farm2-printer-agent.service
```

timerの停止だけでは、実行中のserviceは停止しません。
通常はserviceが終了するまで待ち、`inactive` または `failed` を確認してから更新します。
緊急停止は `sudo systemctl stop farm2-printer-agent.service` ですが、
CUPSへ投入済みのジョブは取り消せず、途中のジョブは「要確認」になる可能性があります。
投入済みジョブの確認・取消はCUPS側で行い、結果不明のジョブを自動再印刷しないでください。

```sh
systemctl status farm2-printer-agent.timer farm2-printer-agent.service
systemctl is-enabled farm2-printer-agent.timer
systemctl list-timers --all farm2-printer-agent.timer
sudo journalctl -u farm2-printer-agent.service -n 100 --no-pager
sudo journalctl -u farm2-printer-agent.service -f
```

ワンショットserviceは正常終了後も `inactive (dead)` になります。
timerの `active (waiting)`、次回予定、serviceの終了コードとJSONログを合わせて確認します。
個別ジョブの成否は終了コードだけで判断せず、Rails画面でも確認してください。

### 更新

停止手順でtimerを無効化し、service終了を確認してから、既存ユーザーで実行します。

```sh
cd /path/to/farm2
git switch develop
git pull --ff-only origin develop
printer_agent/.venv/bin/python -m pip install -r printer_agent/requirements.txt
```

unitに変更があれば、インストール手順に従って再コピー・ユーザーとパスの設定・verifyを行い、
`sudo systemctl daemon-reload` を実行します。
`.venv`、環境ファイル、状態ディレクトリを削除・再作成しません。
`systemctl cat` でdrop-inを含めたTEST_MODEとパスを確認してから、確認用ジョブで1回実行し、
結果を確認後に `sudo systemctl enable --now farm2-printer-agent.timer` で再開します。
実印刷用drop-inはunitをコピーし直しても残ることに注意してください。

### 再起動後の確認と残りの実機試験

以下はRaspberry Pi実機で手動実施します。このPRだけでは実機試験完了にはなりません。
既存の実印刷ジョブに影響しない時間帯に、専用テストジョブで段階的に行います。

- A5・A4それぞれで片面・両面（長辺・短辺）と1部・複数部を指定し、
  CUPSジョブID、Railsの履歴、実際の用紙サイズ・向き・部数を照合する。
- 結果報告時の通信断から復旧し、保存結果の再送だけが行われ、CUPS投入が増えないことを確認する。
  CUPS投入直後の異常終了・再起動で結果が保存されなかった場合は、Railsのタイムアウト後に
  「要確認」になり、無条件に再投入されないことを確認する。状態ファイルを削除して再試行しない。
- timer有効化後にRaspberry Piを再起動し、次のコマンドで自動受付の再開を確認する。
  確認用ジョブを登録して受付・結果報告まで確認し、実印刷モードなら実際の出力も照合する。

```sh
systemctl is-enabled farm2-printer-agent.timer
systemctl status farm2-printer-agent.timer farm2-printer-agent.service
systemctl list-timers --all farm2-printer-agent.timer
sudo journalctl -b -u farm2-printer-agent.service --no-pager
```

`job-media-sheets-completed` はLBP244では信頼できないため、完了判定には使いません。
CUPS投入済みと物理的な印刷完了を区別し、紙の出力を現地で確認します。

## Phase5の検証結果

2026-12-09、Linux / Python 3.13.5で `python -m pytest -q` を実行し、
**82 passed, 1 skipped** でした。既存の80件に加え、既存環境が実印刷モードでも
serviceの起動コマンドがテストモードを優先することと、timerの起動・再実行設定を確認しました。
この環境には `systemd-analyze` がないためunitの構文検証はスキップしています。
同ツールがある環境（GitHub ActionsのUbuntuを含む）ではpytest内で `systemd-analyze verify` も実行します。
`git diff --check` も確認しました。`agent.py` は変更していません。

実機でのservice/timer起動・再起動後の受付再開・残りの印刷試験は未実施です。
上記手順で実機確認後に有効化してください。

参考: [systemd.timerの公式仕様](https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html)。

## Phase4の検証結果（2026-12-06時点）

2026-12-06、Linux / Python 3.13.5で検証しました。

- `python -m pytest printer_agent/tests -q`: **80 passed**。
- `printer_agent/` のみを別ディレクトリにコピーし、`python -m pytest -q -p no:cacheprovider`: **80 passed**。
- テスト対象: 設定、認証、ジョブなし、テストモード、A4/A5と各印刷面のコマンド、PDF異常、
  投入失敗・成否不明、報告の保存・再送、終端HTTP応答、件数上限、排他ロック、秘密情報のマスク、
  HTTP URLの拒否、lp子プロセスへの秘密環境変数の継承防止など。
- Compose YAMLを解析し、既存サービス・ボリュームの設定が変更前と同一であること、
  追加サービスがPython 3.13・profile指定・既存サービスへの依存なしであることを確認。
- `.dockerignore` の `printer_agent/` 除外と、`git diff --check` を確認。

この作業環境にはDockerコマンドがないため、Compose経由のコンテナ実行とRailsイメージのビルドは未検証です。
実際のRails APIへの接続、Raspberry Piでの起動、実機印刷も未実施です。
実APIとの疎通は、配置後に確認用の印刷指示を登録し、上記の `TEST_MODE=1` の手動実行で確認してください。
