# AgentOS-nano

Codex CLI専用の最小構成を目指す、x86_64向けのLinux VMです。Alpine Linuxの仮想マシン向けカーネルとBusyBoxを使い、QEMUでシリアルコンソールまで起動します。ゲストにはCodexの公式Linuxパッケージ、Bash、Git、CA証明書、サンドボックス用のbubblewrapが入ります。

## Windows 11 + WSL2、またはx86_64 Linuxで起動

Ubuntu/Debianの場合、リポジトリをホームディレクトリに置いて次を実行します。QEMUはソフトウェアエミュレーションで起動するため、KVMは不要です。

```bash
sudo apt-get update
sudo apt-get install --no-install-recommends -y qemu-system-x86 e2fsprogs curl ca-certificates git
git clone https://github.com/KG-NINJA/AgentOS-nano.git
cd AgentOS-nano
bash build.sh
bash run.sh
```

ホストで非特権ユーザー名前空間の作成が制限されている場合は、ビルドを `sudo bash build.sh` で実行し、その後 `sudo chown "$(id -u):$(id -g)" dist/disk.img` でディスクの所有者を戻してください。QEMUは一般ユーザーで起動できます。

## 初回ログイン

ゲストの画面で次を実行します。

```bash
codex login --device-auth
git init
codex --sandbox workspace-write --ask-for-approval on-request
```

デバイスコード認証を使う場合は、ChatGPTのセキュリティ設定で有効にします。端末に表示されたURLはWindowsなど手元のブラウザーで開きます。[Codexの公式認証ガイド](https://developers.openai.com/codex/auth)

Codexを閉じた後、ゲストのシェルで `exit` を実行するとVMが停止します。作業場所は `/home/codex/workspace` です。作業ファイルとCodexのログイン状態は仮想ディスク `dist/disk.img` に残ります。ログイン後のディスクには認証情報が含まれるので、共有する場合はログイン前のイメージを使ってください。再ビルド時は既存の `dist/` を別の場所へ移動します。

## 構成と確認

- ゲストはx86_64のAlpine Linux 3.23系で、ビルド時に同系列の署名済みパッケージを取得します。Alpineの最小ルートFSとCodex CLI 0.172.0の配布アーカイブはSHA-256を照合します。
- メモリは768 MiBに設定し、仮想ディスクの容量は6 GiB（スパースファイル）です。QEMUのユーザーモードネットワークを使用し、ホストのディレクトリ共有とポート転送は設定しません。
- `python3 tests/boot.py` を新規ビルド直後に実行すると、QEMU起動、一般ユーザーでのCodexサインイン画面の表示、サンドボックスの書き込み制御、ゲストからの通信、再起動後のファイル保存を確認できます。
- この初版はQEMUでの直接起動用です。起動用USBやISO、ARM64は対象外です。
