# Viral SFX reference — 用途別の効果音マップ

出典: @louisbuildsbrands のリール（2026-11-27投稿、19秒、再生20.9万回・いいね4,131・コメント2,203。2026-12-26確認）
https://www.instagram.com/reel/DgPigKgp13v/

ショート動画で頻出する効果音を、名前ではなく「用途」で整理した一覧。素材そのものは取り込まない。Among Us や Vine Boom のような権利者のあるミーム音源はダウンロード・再利用せず、sound bank の CC0 パックから同じ用途の音を選ぶ（`catalog/audio.json` の soundBank / roles、`node tools/sound-bank.mjs`）。

| 通称 | 用途 | sound bank role への対応 |
| --- | --- | --- |
| Faah | 注意を引く（冒頭・転換の頭） | `hook_hit` |
| Riser | 緊張・期待を高める（回収の直前） | `suspense` |
| Whoosh | トランジションを滑らかにする | `transition` |
| Among Us | 予想外のものを明かす | `reveal` |
| Core | 発言・主張を重要に見せる | `impact` |
| Vine Boom | 発言をコミカルにする | `thud` / `fail` |

## 使い方

- 効果音は用途で選ぶ。名前の流行ではなく、そのカットで視聴者に何を感じさせるか（注意／緊張／滑らかさ／驚き／重み／笑い）で決める。
- 1カットに鳴らすのは原則1つ。毎カット鳴らすと用途が消える（`docs/agent-video-craft.md` の音の原則に従う）。
- 配布元が「コメントでダウンロード」を促す素材は、権利条件が不明なため取り込まない。同じ用途の CC0 音で代替する。
- 新しい用途が増えたらこの表に足す。role が足りない場合は sound bank 側の roles 拡張を検討する。
