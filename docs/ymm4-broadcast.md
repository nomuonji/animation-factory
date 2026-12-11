# YMM4 番組演出ライン（実験ブランチ）
 
YouTube横長解説、二人の掛け合い、クイズ、テレビ風情報パネルを宣言データから作る。キャラクターはオリジナルの2人、音声はVOICEVOX（話者ごとの使用条件とクレジットを確認）。東方ProjectのキャラやAquesTalkの商用許諾を暗黙に仮定しない。
 
## 編集計画
`tools/ymm4/plans/*.json`。既存サンプルは `percent-vs-point.json`。version=1、1920×1080/30fps、title/series/episode/hosts/scenes。2–12シーン、4–48台詞、実音声で尺を決める（10–120秒）。入力のシーン・台詞・色・グラフ値はコンパイラで検証。冒頭はopening。
 
| layout | fields | 演出 |
|---|---|---|
| opening | headline, subhead | 導入タイトル、問い、番組帯 |
| quiz | headline, options[2], answer(0/1), lines[].reveal | 選択肢、正解発表、発表音 |
| compare | headline, cards[2].label/value/detail | 左右比較、数値・計算式 |
| chart | headline, bars[2].label/value/max | 同一ゼロ起点の棒グラフ |
| takeaway | headline, subhead | まとめボード |
 
各シーンにはchapter、lines。各台詞はwho=A/B、text（読み上げ）、caption（区切りは |）、任意gap（0.08–2秒）、任意emphasis（強調文字）、quizではreveal（正解を出す台詞）。captionは2行以内。台詞の内容・事実根拠・話の面白さ・演出を作者が設計する。サンプルのような問い→回答→視覚説明→まとめは一例で、全動画を同一構成にしない。
 
## 実行
Windows GitHub Actionsの実験ブランチで `YMM4 cloud native render probe` を実行。既存成功済み baseline/craft/production/skit は YMM4_PROBE_PROFILE で保持。broadcast のプラン指定は YMM4_PLAN_PATH（リポジトリ相対、tools/ymm4/plans配下のJSON限定）。YMM4本体による出力。MCPはネイティブ項目の種型取得、保存・再読込に使用。商用許諾未確認のため現段階で公開・商用配信に使わない。
 
## 再利用単位と検査
- 原創立ち絵の口パクを台詞波形から生成し、話者表示と非話者ポーズを分ける。
- 章見出し・番組帯・テロップ・数値・強調文字はネイティブTextItem。背景の幾何形状、立ち絵は画像素材。短いワイプはネイティブ移動。
- VOICEVOX台詞、原創BGM、場面切替音、正解音は別々のAudioItem。BGM素材は台詞時間に応じて音量を下げる。
- YMMP再保存、フレーム数、完全デコード、字幕表示、正解色、グラフの長さ、各台詞のPCM検査。技術QAを面白さや視聴品質の証明と混同しない。
 
## 制約
長尺番組、任意素材の取り込み、実写・切り抜きへの合成、モザイクや多様な標準プラグイン、複雑なイージング、縦型版、アニメーション素材の持ち運びと一括再リンクは今後の検証対象。既存のAnimation Factoryを置換せず、制作方式の一つとして追加する。
