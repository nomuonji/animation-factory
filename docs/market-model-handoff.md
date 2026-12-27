# Shorts v3 の市場モデル参照

市場モデルは題材選定後の仮説を確認するために使う。視聴数、購買意欲、
素材の権利、編集合格をモデルから推定しない。通常の素材先行・視聴確認・
公開審査はそのまま必要。

1. My Portal で対象を選び、`consumer_model_get` に正確な版と
   `handoff: {destination: "video", caseIds: [...]}` を指定する。
2. 返った handoff を、リポジトリ外または `.private/` に JSON として置く。
   モデルの原文・個人情報・実測記録を公開ブリーフへ貼らない。
3. 現行の `short.json` と対照案、変更理由、測定方法を指定する。

```sh
receipt=$(python tools/market-handoff/bridge.py record \
  --brief productions/example-clip/short.json \
  --handoff /path/to/private-handoff.json \
  --control "既存の説明順" \
  --decision "対象者の誤読を先に示す。根拠は個別事例に限る" \
  --measure "72時間の視聴と翌日の想起を別々に記録")
python tools/market-handoff/bridge.py verify \
  --brief productions/example-clip/short.json \
  --receipt "$receipt" \
  --handoff /path/to/private-handoff.json
```

記録は `.private/market-handoffs/` のみに作り、同一内容の再実行は同じ記録を返す。
ブリーフや handoff が変わったら、新しい判断を記録する。ハッシュは変更検知用で、
原典の真偽、学習効果、権利、公開許可を証明しない。公開物の生成や配信は行わない。

検査は `python -m unittest discover -s tools/market-handoff -v`。
