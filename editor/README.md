# Chat から動画を作る

Chat は台本と演出指定を GitHub に書き、GitHub Actions の Editor render が素材を配布元から取得し、照合・合成・試写用書き出しを行う。Chat 端末のソフトやネットワークに依存しない。投稿機能はない。

## 会話からの実行

1. nomuonji/animation-factory の最新 main から案件ごとに新しい editor-jobs/<案件名> ブランチを作る。editor/job.json を読み、台詞・字幕・効果の指定を案件用に置き換える。元の台本を流用したままにしない。JSONファイルの変更をコミットし main 宛てのドラフトPRを作成。push だけでは起動しない。見本の要求でも promise に目的を書き差分を作る。GitHub画面からは workflow_dispatch の job に editor/ 配下の JSON ファイル名を渡してもよい。
2. PRの最新 head SHA で workflow runs を検索。Editor render の完了まで同じ実行を追う。失敗時は job ログで取得・照合・TTS・合成を切り分ける。変更された素材のハッシュを無条件に更新しない。代替IDを選び同じPRの job.json を修正。通信障害は失敗ジョブを再実行。
3. 成功した run の editor-preview- で始まる artifact を取得。final.mp4、preview.jpg、cut.json、sources.json、reviews と、対話時の timeline.json・dialogue.srt・YMM4.csv を確認し、ユーザーにMP4を渡す。失敗時の診断用ファイルを成功扱いしない。7日以内に回収。試作専用PRは回収後にマージせず閉じる。既存の公開ゲートと台帳はそのまま。
4. GitHub連携の操作名は fetch_commit、create_branch、fetch_file、update_file、create_pull_request、fetch_commit_workflow_runs、fetch_workflow_run_jobs、fetch_workflow_job_logs、fetch_workflow_run_artifacts、download_workflow_artifact。連携が読取専用なら不足しているGitHub権限を明示する。

## 指定

- 台本入力は dialogue の順に Irodori 二役、BGM、口パク、字幕を合成。role は A / B。長い文は短く区切り、caption は各行16文字まで2行、headline は各行10文字まで。vertical は縦なら true、横なら false。元動画を編集する時は dialogue の代わりに video にリポジトリ内の音声付き MP4 パスと、全尺を覆う beats を指定する。権利のない原素材をコミットしない。
- cues の line は0始まりの台詞番号。実際の発話開始＋発話秒数×fraction＋offset秒から length 秒。固定秒なら line の代わりに at を使う。video 入力は at。音の db は原音へのゲイン。曲や台詞を潰さず、意味の変化に合わせて重ねる。
- 映像IDは blue（あおもや四隅PNG）、white / black（みりんの集中線MP4）、shake（あおもや .ymmt の揺れ幅を部分移植）。映像と音を両方指定する。YMM4やPremiereのネイティブ実行はしない。素材帳の全テンプレートが動作するわけではない。新しい形式は runner.py に対応を加えて実ファイルで検証する。
- 音IDは .claude/skills/youtube-duo-edit/references/SoundStock.json。例 a0 和太鼓、a22 ピコッ、a96 正解、a134 ツッコミ、m78 電話。効果音ラボの配布ページで名称からダウンロード先を解決する。音源単体の再配布、学習、Content ID登録を避ける。規約・利用範囲を制作ごとに再確認。
- promise と beats は retention.md の構成記録。試写時の観測と実視聴者の評価は区別する。

## 固定キャラ・研究ベース長編の再利用

[Ganbaru V4基準と資産](ganbaru-approved.md)、[短尺job見本](ganbaru-v4-reference.json) を参照。従来の非castジョブは互換経路を残すが、新しい固定キャラは voice.engine=irodori のバンク指定が必須。アーカイブ済みのvoice.ggufは設計モデルを再取得せず使用。試作は prototype を指定し、最大60秒・18台詞・350文字の上限を先に検査する。全尺は完成工程に限る。

## 長編・ショート共通の採用済み知見（2026-12-13）
制作前に [共通動画制作契約](../docs/video-cross-format-method.md) を参照する。Ganbaruとドパ英語で得た音声単独理解、固定話者の品質管理、キャラ関係、画面重心、実素材・BGM、短い代表場面検証を形式に合わせて適用する。個別エンジンの未実装部分・全尺未検収は契約に明記。
