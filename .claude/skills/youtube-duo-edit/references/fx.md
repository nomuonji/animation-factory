# 汎用映像効果・音響カタログ

番号は FX56 の順。番号をキーワードへ置き換える。1.5秒ずつの見本は比較用で、本番の推奨間隔ではない。

## 任意の動画に後付け

Python 3.10以上、NumPy、Pillow、FFmpeg・ffprobe（PATH上）を用意。日本語書体は Linux fonts-noto-cjk、他の環境は FX_FONT 環境変数に日本語太字フォントファイルのパスを設定。以下を cues.json に保存して python scripts/fx.py input.mp4 cues.json output.mp4 を実行する。出力は新規ファイル。回転情報は事前に映像へ反映し、縦横とも120px以上の偶数ピクセルにする。30fps H.264、音声は第一音声と指定SEを合成したAAC。既に焼き込んだ字幕も画像ごと変形する。可能なら字幕なし素材を先に加工。

~~~json
[
  {"at":0.3,"recipe":"detail","x":0.32,"y":0.4},
  {"at":2.2,"fx":"slam","text":"まさか","sound":"thud","dur":0.8},
  {"at":3.4,"sound":"click","gain":0.35}
]
~~~

- at は先頭からの秒、dur は単体の秒数（既定0.5）。x,y は左上0〜右下1。文字系の text は短い一行。color は文字や線の色。gain はSEの倍率で既定0.55。配列の順で重ねる。カット転換は前フレームを保持し、現在の映像を開く。編集点の最初のフレームに合わせる。先頭なら暗色から始まる。
- 既存の duo.py の台本には行ごとに "effects":[{"recipe":"retort","text":"そこ!?","offset":0.04}] を足す。offset は発話開始からの秒。onReveal を true にすると当該行の reveal まで待つ。画面効果は字幕帯を避ける。既存の hit とSEを重複させない。
- 寄りは話者の顔に、丸印は対象に座標を合わせる。演出は観客が見てほしい場所・転調・間で決める。見出しや答えを隠す場合は位置か時間を変える。文字の先出しを検査。高速の揺れ・色ずれは短くし、連続させない。無音の余白も比較する。
- 製作前に音の権利を確認し、声を覆わないか、スマホ画面のUIや字幕と干渉しないか実物で検査する。

## 組み合わせ MIX12 順

01 retort ツッコミ、02 doubt 疑問、03 detail 注目、04 evidence 拡大、05 wrong 不正解、06 win 成功、07 replay リプレイ、08 chapter 章送り、09 shock 衝撃、10 memory 回想、11 panic 動揺、12 reveal 発表。各時刻と構成は recipes.json に収録。recipe で text を指定すると文字を上書きできる。

## 単体

### CAMERA

- 01 punch 瞬間ズーム
- 02 drift 忍び寄り
- 03 pull 引きの間
- 04 quake 衝撃シェイク
- 05 tilt 傾きツッコミ
- 06 snap 二段寄り
- 07 bounce 弾む着地
- 08 dolly 横スライド

### TYPE

- 09 slam 叩きつけ文字
- 10 type 一文字ずつ
- 11 marker マーカー
- 12 stamp 判定ハンコ
- 13 bubble 吹き出し
- 14 tag 帯テロップ
- 15 jump 踊る文字
- 16 echo 文字残像

### FOCUS

- 17 spot スポットライト
- 18 lens 拡大ルーペ
- 19 ring 手描き丸
- 20 arrow 追い矢印
- 21 target ピント枠
- 22 rays 集中線
- 23 spark 星のきらめき
- 24 confetti 紙吹雪

### LOOK

- 25 noir 白黒落ち
- 26 vhs アナログ再生
- 27 split 色ずれ
- 28 mosaic モザイク
- 29 ghost 多重残像
- 30 film 回想フィルム
- 31 cold 青ざめ
- 32 comic ポスター調

### CUT

- 33 diagonal 斜めワイプ
- 34 iris 円形開き
- 35 blinds ブラインド
- 36 push 押し出し
- 37 tiles タイル反転
- 38 shutter シャッター
- 39 tear 破り紙
- 40 scan 走査線切替

### SOUND

- 41 pop 一撃
- 42 ding 高音
- 43 click クリック
- 44 thud 着地
- 45 low 低音
- 46 sweep 風切り
- 47 zip 高速移動
- 48 scratch スクラッチ
- 49 bell 通知
- 50 fail 失敗
- 51 success 成功
- 52 snap 指鳴らし
- 53 tick カウント
- 54 sparkle きらめき
- 55 drum 二打
- 56 roll ロール
