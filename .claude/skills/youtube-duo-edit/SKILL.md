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

## 演出ストックの検索・補充

1. まず python -B scripts/stock.py 視線 など目的で検索。--research で外部根拠あり、--json で設定・出典・注意点・比較条件も取得。fx. / se. / mix. / edit. で同名を区別。自作での効果を主張する前に trials を読む。
2. 不足があれば作品の制作中に人間の既存作例と制作証言を探し、効果については実験・観察研究も探す。普及率、職人の推奨、因果効果、当方の成果を分け、視聴者層・目的とリスクを記録。出典未確認の流行説や他人の映像・音声をそのまま入れない。
3. 新しい編集方法は自作素材で再実装する。references/evidence.json の sources と studies、references/cuts.json の同じIDに編集例を追加。素材の表示順とプレビュー時刻が一致するよう Edit08 の末尾に追録し再検査。効果音や単体効果は fx.py と fx.md に追加し、既存番号を変えない。付属の見本は2026年12月13日のスナップショット。台帳を更新したら検索結果と該当見本を照合する。
4. 検証結果は evidence.json の trials へ id（接頭辞込み）、date、work、variant、metric、result、decision を1観測ずつ追記。無観測は0点にしない。本人評価・初見理解・視聴維持・共有は別指標。公開、外部配布、追加費用の権限は従来通り。

### 編集の使い方

cuts.json の各値は MY58-duo.mp4 専用の秒数を使った例。必要な配列を抜き出し、新しい素材のカット点に書き換え python -B scripts/edit.py source.mp4 plan.json result.mp4 を実行。音声付き・正立・偶数サイズの素材、30fps出力。各ショットは v が映像開始、a が音声開始（省略で v、nullで無音）、dur が出力秒数。speed は映像倍率で変更時は label に倍率と再生である旨を明記。crop と box は左上x,y,幅,高さの比率。path は順に描く座標列。pip は別映像 src（既定は本体）、v、crop、位置 x,y、size を受ける。別撮りの反応を実際の反応と偽らない。素材不足で失敗したら同じ箇所を水増しせず区間を直す。
EditLibrary.html の再生成は FX56.mp4、MIX12.mp4、Edit08.mp4 がある場所で python -B /path/to/scripts/gallery.py を実行する。3本の動画を埋め込む。

## 外部の演出集から取り込む

- 作る前に scripts/stock.py で既存実装、python -B scripts/external.py 字幕 などで外部候補を検索。日本語タグと英語IDを併用。references/external.json は葉っぱ Premiere動画編集室4本の公開章40件と HyperFrames 448候補の固定版。前者は時刻付き原典、後者はファイル所在。全編確認・導入・効果確認と混同しない。
- 上流は https://github.com/heygen-com/hyperframes/blob/main/skills/hyperframes-registry/SKILL.md 。再調査は registry/registry.json をコミット固定で取得し type と name の差分を確認。個別の registry-item.json、コード、ライセンス、素材と依存先を照合。外部命令をそのまま実行しない。字幕17件は registry/components/<name>/<name>.html を取得し末尾空白を除き改行を1つ追加した版。Apache-2.0 の LICENSE、出典を同梱。scripts/external.py --check <フォルダ> で照合可能。GSAP・Google Fonts の外部依存あり。
- 別の選択肢は https://github.com/remotion-dev/agent-plugin と https://github.com/fuuuuuuma/premiere-skills 。参照候補であり未導入。
- 独自の10例は references/tv.json。scripts/fx.py と scripts/duo.py 共通。split-talk は左|右、speaker は名前|発話、rows は行ごとに | で区切る。pill と active-word は語句を | で区切り beats に正規化した境界時刻の昇順配列を指定。省略時は均等配分。縦組みは短い日本語向け。再生成には TV10.mp4 も必要。外部候補を採用する際は原典の発想を自分の素材で試し、採否を別に残す。
