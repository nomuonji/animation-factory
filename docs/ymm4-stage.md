# YMM4 Stage v2 — 番組の演出設計
## 設計の変更
v1 の固定 layout は保持し、stage は独立した画面構成エンジン。テーマ、ホスト配置、カット、タイミング、視覚部品、テロップの書体・色・ネイティブエフェクトを別々に選択できる。すべての動画を同じレイアウトで作らない。
 
## 入力
例: tools/ymm4/plans/percent-stage-v2.json
version=2, 1920×1080, fps=30。シーンは2–30、台詞は4–120、合成後尺10–300秒。stage は実音声長からフレームを決める。
 
- scenes: theme (midnight/paper/urgent), hosts (none/corners/duet), transition (cut/wipe/flash), chapter, lines, cues
- lines: who (A/B), text, caption（| で改行、2行以内）、emotion (neutral/confident/confused/excited), gap 秒
- cues: type text/shape/grid/asset/sound。line（当該シーンの0始まりの台詞番号）または省略でシーン開始。endLine, delay 秒, duration 秒を指定可能。layer は前後関係の優先度であり、コンパイラが重複のないネイティブレーンに割り付ける。1シーン最大22視覚部品。
- text: text, x,y,size,style。style は ink/paper/muted/teal/hero/gold/impact/urgent/subtitle。装飾用の outline, shadow, half-tone shadow は実際のYMM4から種型を取得。
- shape: shape=rect/ellipse/arrow/rays, x,y,w,h,fill, radius (rect)
- grid: x,y,w,h,columns,rows,filled,fill,empty,last (任意の最後の塗り色)
- asset: asset, x,y,w,h。assets に kind=image/video, path（tools/ymm4/media 以下）, width,height, rights, video は秒数 seconds を明記。動画は開始0秒のミュート配置。外部素材の自動取得はしない。権利記載は利用者の権利確認の代替ではない。
- sound: name=hit/answer/tick/whoosh
- motion: none/pop/slide/fade/rise/punch。native Zoom/X/Y/Opacity/FadeIn を使用。pop はオーバーシュートして静止。静止素材のみ分割演出可能。
 
## 演出上の原則
1. まず視聴者の理解と反応を設計する。章ごとの必要な情報だけを出す。数字・答えを先に見せない。
2. 主題が変わる瞬間に画面構成も変える。説明中は不要なワイプや強調を使わない。
3. 人物が図や数値を遮る場合は hosts=none。人物の色・声・表情に一貫性を持たせる。
4. テロップは安全領域、視認性、表示時間を確保。要点だけ大型文字。連続する過剰な振動や発光を避ける。
5. BGM は音声の妨げにならないようダッキング。両話者ともクリーンなEQとラウドネス処理。明示的なジングルは情報の変化に同期。
 
## 実行と制約
experiment/ymm4-cloud の実験用 stage プロファイル。YMM4_PLAN_PATH でリポジトリ相対の別JSONを指定。以前の baseline/craft/production/skit/broadcast は維持。ネイティブYMMPを保存し、YMM4本体による再保存・映像・音声出力を検査する。
実機エフェクト一覧にはノイズも含まれる。列挙だけの型は使用可能・検証済みとみなさない。使ったネイティブ型と出力は個別に検査する。メディアの任意取り込みは別受入試験が必要。商用利用の許諾未確認・本番統合なし・公開なし。

## 実機検収（v2）
- [初回成功](https://github.com/nomuonji/animation-factory/actions/runs/48860305620)
- [仕上げ版成功](https://github.com/nomuonji/animation-factory/actions/runs/48861663472)（commit 064501619ba4a5381bad4dd587d0e9ef10a14de4）
- [成果物](https://github.com/nomuonji/animation-factory/actions/runs/48861663472/artifacts/16561774485)
- 45.3秒/1359映像フレーム、1920×1080/30fps、6シーン、13台詞、189ネイティブ項目、47視覚キュー、58口形区間。
- OutlineEffect: StrokeBrush.Parameter.Color、StrokeThickness。ShadowEffect: Brush.Parameter.Color、X/Y/Blur/Opacity。HalfToneShadowEffect: Color、X/Y/Distance等。ネイティブ保存スキーマで確認。型一覧のみを対応済みと数えない。
- VideoItem: 1280×352の6秒原創モーション素材を生成し、4.57秒間を実際のネイティブ動画項目で合成。任意の外部ファイル・映像のトリムや音声付き編集は別途受入試験を要する。
- plan.pixelChecks: scene/line/x/y/rgb/name の宣言的実映像検査。正解色、追加セル、既存セル保存の5検査合格。
- 音声のみ最終マスタリング。-15.88 LUFS、-1.43 dBTP、映像ストリームSHA256一致。元のYMM4 MP4とマスター両方保存。
- 起動/認証/実機編集/再保存/全デコードを確認。映像の質、長尺の視聴維持、独立聴感評価、実際の素材権利、MCP商用許諾は別問題。
- 既存mainを変更せず、実験ブランチのみ。定期監視なし。
