---
name: youtube-duo-edit
description: 任意の動画のカメラ・テロップ・画面転換・SE追加にも使う。MY-58の本人好評版に沿い、YouTuber風の掛け合い、Irodori二役、YMM4向け台本、音量連動口パク、ツッコミ、音楽と間を組み合わせる。長編横動画の章、MY-50のバズ動画、ゆっくり風解説や会話コントで、台本・演出・収録・編集・再現が必要なときに使う。
---

# 掛け合い編集

2026-12-13 本人が好評としたのは MY58-duo.mp4 の方向性。無声図解だけの旧36秒版は不採用。キャラの見た目・秒数・題材を固定しない。リポジトリで使う場合は AGENTS.md と docs/agent-video-craft.md、選択した制作ラインの手順を読む。

## 最初に観客の予想を書く

1. Aが視聴者の切実な疑問を口にし、Bが短く返す。Aの誤解が合理的に見える状況を先に見せる。元作は「撮ってる人、帰れなくない？」「置いてきたのはカメラです」「あ、人には優しい」。ボケに説明を足さない。
2. 次の問いを映像で起こす。月面なら無人なのに画角が上がる。Aに「飛んだら押す」を実演させ、機体が消えた画面を一拍見せる。失敗を見た後で原因を説明し、時計を見て操作した事実を最後の「画面ガン見」で回収する。事実と仮想実験を区別して出典を残す。
3. 通常は二人の引き。誤解が崩れる一言だけ寄り・集中線・太い縁取り・短い音を重ねる。直後は引く。連続の寄り、立ち絵の二重描画、先に答えが読める字幕を除く。語りの代わりになる実写・実演・図を別カットで挟む。下記の共通レンダラーは会話カット専用。題材固有の動きは別素材として編集し、月面版の実装は references/lunar.md を参照。
4. MY-58 は章ごとに発見と見せ場を変え、全編で冒頭を回収。MY-50 は最初の画で状況を理解できるようにし、共有したくなる逆転まで最短で進む。縦への単純クロップを避ける。尺の指定がなければ内容で決める。掛け合いで弱まる企画には強制しない。

## 収録と実行

Linux、Python 3.10以上、Pillow、NumPy、FFmpeg（libx264/AAC）、fonts-noto-cjk を用意。下記はこのファイルのあるディレクトリから実行。出力先は未作成のパスを指定する。

~~~bash
irodori-cpu pull irodori-tts-v5-mf
python scripts/duo.py references/dialogue.json out
python scripts/duo.py references/dialogue.json vertical --takes out --vertical
~~~

Irodori CPU v0.1.1 の導入は nomuonji/animation-factory の .github/workflows/irodori-smoke.yml の固定版とハッシュを参照。実績設定は threads 2、f32、speed 1.1、A seed 42、B seed 17。声質の固定は保証されない。本人の声真似を避け、声の連続性を必ず耳で検査。使えない環境では収録環境で生成した 0.wav からの連番を --takes で渡す。無音への置換禁止。

- references/dialogue.json を複製し行順に role A/B と text を書く。読み仮名は text、画面表記は caption。各行の caption と before は1行16字以内、headline は10字以内、各2行まで。改行は JSON の \n。長いセリフは息継ぎで割る。
- gap は発話後の秒数。通常0.105、切り返し0.3〜0.5、実演待ち1.15を出発点に聴いて直す。quiet は伴奏の打音を止め、hit は up / drop、close は話者の寄り。before と reveal（発話長に対する0〜1の間の比率）で字幕と見出しの答えを遅らせる。発音位置に合わせ調整。
- --takes の take は既存WAV番号。省略時は行番号。収録し直すときは台本とテイクの一致を確認。references/short.json は元作の2、3、4番を使う縦横検査用。新規収録時は take を外す。
- duo.mp4、dialogue.wav、music-fx.wav、mix.wav、timeline.json、dialogue.srt、YMM4.csv を出力。YMM4台本はミミ・モニタの二役。端末で読み込む場合は合成声の二重再生を避ける。YMM3/4ネイティブプロジェクトの生成ではない。

## 合否

実音声で冒頭・寄り・沈黙・回収をつないで確認。小画面で全カット、字幕切替の前後、UI被り、口の開閉、声の役割、SEのマスキングを検査。下記で全編デコードし、黒画面・音量・ピークと最終行の欠落を確認。目安は -16 LUFS、true peak -1.5 dBTP。再生確認できない項目は未検証と記録。技術合格、独立初見、本人採否、公開実績を分離し、無断公開しない。

~~~bash
ffmpeg -hide_banner -i out/duo.mp4 -vf blackdetect=d=0.05 -af ebur128=peak=true -f null -
~~~

## 実物でギャグを回収する

職場コントなら references/calendar.json を参照。scripts/office.py が予定表・招待・空席・通知などの小道具を描く。stage はこの作例の場面名で、他の題材に「働く時間がない」などの作例文言を流用しない。異なる題材では stage を省略するか専用の素材を作る。台詞に出る前に結論を小道具で漏らさないこと。検証結果は references/edit-notes.md に追記する。

レンダリング後に python scripts/check.py out を実行する。完成MP4の字幕帯に文字が存在する時刻とSRTを全フレームで照合し、out/review.jpg を作る。文字列の正しさ・表情・声質・笑いは別途確認。反応待ちで字幕を消す仕様。旧作や任意動画の検査には使わない。

## 汎用エフェクト

2026-12-13 本人から予定表版は悪化との評価。題材固有の場面追加を共通能力の向上と扱わない。月面版の好評と区別する。既存動画を含む編集では references/fx.md の40映像効果・16音・12組から目的に合うものだけを選ぶ。任意MP4向け scripts/fx.py と掛け合いの effects で同じ定義を使える。素材を増やしただけで採用判定しない。
