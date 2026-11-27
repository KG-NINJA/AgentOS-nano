# AgentOS-nano

小型端末でCodex CLIを動かすためのLinux環境です。Raspberry Pi Zero 2 W用の構成と、x86_64のWindows 11 + WSL2で試せるAlpine Linux VMを用意しています。配布するのはOSのビルド手順と依存パッケージの設定です。Codex CLIは端末の準備後に各自でインストールします。

## Raspberry Pi Zero 2 W

| 機種 | Codex CLI |
| --- | --- |
| Raspberry Pi Zero 2 W / Zero 2 W with headers | Cortex-A53、RAM 512 MB。64-bit Raspberry Pi OS Liteを使用 |
| Raspberry Pi Zero / Zero W / Zero WH | ARMv6、32-bit。公式Linux ARM64版の対象外 |
| Raspberry Pi 3A+などのARM64機種 | 同じ64-bit Lite構成を使用可能な候補 |

[Raspberry PiのZeroシリーズ仕様](https://www.raspberrypi.com/documentation/computers/zero.html) · [Codexの公式Linux配布](https://github.com/openai/codex#installing-and-running-codex-cli)

### 公式イメージを使う

Raspberry Pi Imagerで **Raspberry Pi OS Lite (64-bit)** を選びます。2.4 GHzのWi-Fi、一般ユーザー、SSH公開鍵を設定して起動します。microSDは16 GBを目安にしてください。SSHで接続したら、Pi側で実行します。

```bash
sudo apt-get update
sudo apt-get install --no-install-recommends -y git
git clone https://github.com/KG-NINJA/AgentOS-nano.git
cd AgentOS-nano
sudo bash pi/install.sh
swapon --show
```

セットアップにはBash、Git、curl、CA証明書、bubblewrap、低メモリ向けのスワップ管理 `rpi-swap` が含まれます。`swapon --show` が空なら再起動して確認してください。512 MBではCodexは1セッションずつ起動してください。

### microSD用のベースイメージをビルドする

特権コンテナを実行できるDocker EngineのあるLinux環境で、リポジトリ直下から実行します。

```bash
bash pi/build-image.sh
```

公式のpi-genでRaspberry Pi OS Liteをビルドし、依存パッケージを組み込みます。イメージの出力先は完了時に表示されます。Raspberry Pi Imagerの「カスタムイメージを使う」で生成した `.img.xz` を選びます。ImagerのカスタマイズでWi-Fi、ユーザー、SSH公開鍵を設定します。カスタマイズが提示されない場合は、上の公式イメージの手順で導入できます。

## x86_64の開発用VM

Windows 11 + WSL2またはx86_64 LinuxのUbuntu/Debianで実行します。QEMUはソフトウェアエミュレーションで起動するため、KVMは不要です。

```bash
sudo apt-get update
sudo apt-get install --no-install-recommends -y qemu-system-x86 e2fsprogs curl ca-certificates git
git clone https://github.com/KG-NINJA/AgentOS-nano.git
cd AgentOS-nano
bash build.sh
bash run.sh
```

ホストで非特権ユーザー名前空間の作成が制限されている場合は、ビルドを `sudo bash build.sh` で実行し、その後 `sudo chown "$(id -u):$(id -g)" dist/disk.img` でディスクの所有者を戻してください。QEMUは一般ユーザーで起動できます。

Codexを閉じた後、ゲストのシェルで `exit` を実行するとVMが停止します。作業場所は `/home/codex/workspace` です。作業ファイルとCodexのログイン状態は仮想ディスク `dist/disk.img` に残ります。ログイン後のディスクには認証情報が含まれるので、共有する場合はログイン前のイメージを使ってください。再ビルド時は既存の `dist/` を別の場所へ移動します。

### VMの構成と確認

- ゲストはx86_64のAlpine Linux 3.23系で、ビルド時に同系列の署名済みパッケージを取得します。Alpineの最小ルートFSの配布アーカイブはSHA-256を照合します。
- メモリは768 MiBに設定し、仮想ディスクの容量は6 GiB（スパースファイル）です。QEMUのユーザーモードネットワークを使用し、ホストのディレクトリ共有とポート転送は設定しません。
- `python3 tests/boot.py` を新規ビルド直後に実行すると、QEMU起動、一般ユーザーでの依存コマンド、Codex CLIが未導入であること、bubblewrapの書き込み制御、ゲストからの通信、再起動後のファイル保存を確認できます。
- x86_64の生成物はQEMUでの直接起動用です。Pi向けのmicroSDイメージは別のビルド手順を使います。


## Codex CLIを各自でインストールする

PiまたはVM上で、一般ユーザーとして [OpenAI公式の導入手順](https://github.com/openai/codex#installing-and-running-codex-cli) を実行します。

```bash
curl -fsSL https://chatgpt.com/codex/install.sh | sh
export PATH="$HOME/.local/bin:$PATH"
codex --version
```

ChatGPTで使う場合は、ChatGPTのセキュリティ設定でデバイスコード認証を有効にします。端末で `codex login --device-auth` を実行し、表示されたURLを手元のブラウザーで開きます。[公式認証ガイド](https://developers.openai.com/codex/auth)

```bash
mkdir -p ~/workspace
cd ~/workspace
git init
codex --sandbox workspace-write --ask-for-approval on-request
```

## 第三者のソフトウェアと商標

AgentOS-nanoは独立したプロジェクトです。第三者のソフトウェアには各提供元のライセンスが適用されます。生成したOSイメージを再配布する場合は、含まれるパッケージとファームウェアの配布条件を確認してください。

Raspberry Pi is a trademark of Raspberry Pi Ltd.
