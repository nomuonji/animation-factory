# 動画制作の共通作業手順

モデルや編集ソフトを問わず下記を共通にする。Python 3.11以上、ffmpeg、ffprobe を使う。コマンドはこの references の親から実行。相対パスは制作先に合わせる。

## 初回と再開

- python scripts/retention.py example ./baseline で基準作の6場面と36件の使用記録を展開。本人が支持したのは高密度な演出の方向。動画取得用IDは libfile_cffd6e51c7f081919144d8e180d6f759。取得できなくても展開した cut.json と使用記録を読める。
- python scripts/retention.py init ./episode-v1 で新作を開始。既存なら cut.json、experiment.json、reviews の最新検査、前版の本人評価から再開。実素材は assets、声・曲・SEは stems、完成映像は renders、検査と試写は reviews。配布禁止素材をGitに入れない。正式な制作台帳の話数と版に紐付ける。
- 実行環境が違えば同じJSONを読み書きし、下記検査を可能な環境で行う。アカウントや特定のモデルの記憶を前提にしない。

## 編集

1. cut.json の promise に視聴者が持ち帰る一つの答えを書く。beats に開始・終了秒、今気になること、何が変わるか、画、音、得られる答えを記入。次の変化がない説明は削るか、例を先に見せる。冒頭の挨拶だけで待たせない。答えの不必要な引き延ばしを避ける。
2. python scripts/stock.py --free --json と python scripts/stock.py --sound --json で実素材を選ぶ。配布元で条件を再確認。音声の語尾とカットを先に決め、編集ソフトで実ファイルを読み込む。カット前の予告音、動きに合う打音、反応の寄り、余韻を組み合わせる。スマホで台詞と表情が追えるか確認。
3. cues に start、end（秒）、track（picture / sound）、method（direct 実使用 / partial 部分移植 / reference 参考）、name、source、terms、sha256 を記録。実素材のSHA256は取得したファイルから計算。基準例は歴史的な使用記録なので再使用時に現物を照合。コード用プリセットを創作の代替に使わない。
4. python scripts/retention.py review ./episode-v1 ./episode-v1/renders/final.mp4 で完成動画をデコード。unplanned は構成の空白、review_windows は外部素材の記録が一定時間ない区間（--gap で秒数指定、既定3秒）。signals は静止・無音・音量の観測。いずれも離脱の証明ではない。再生して見えている実素材、音の同期、音の重なり、意図した間を点検。画だけ・音だけ・通しの順で弱い区間を直し、再出力後に再検査。未試写ならその旨を残す。

## 改善と拡張

- 次版は別ディレクトリで experiment.json に前版ハッシュ、対象秒、観測根拠、仮説、変更を記録。本人評価、公開後の視聴維持、教材の理解度は別欄。未観測は null のまま。離脱候補と前後の場面を対照し、まず一つの原因を変えて比較する。実測時は媒体、動画ID、期間、視聴数も evidence に残す。採用・保留・棄却と理由を decision に書く。無断で公開しない。
- 基準作の次の試験は 25.92–29.84 秒。比較二行が静止する区間で、朗読に合わせて動詞の下線を移す。原文の読みやすさと離脱の両方を比較。実測前に成功と記録しない。
- 新しい配布先は作者別に利用条件、取得日、実使用例を追加。映像は editors.md と free.json、音は SoundStock.json と同じ形式で作者別に SoundStock-作者名.json として保存すると自動で検索対象になる。既存IDと基準作の記録は保持。成功例だけでなく不採用例・理由も残す。再現性のある改善を共通手順に反映。更新後は python -B scripts/test_retention.py を実行。
