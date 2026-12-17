---
nav_exclude: true
---

# 伙伴权重 OBS 交付

> 一句话：权重只进 OBS——不走邮件、网盘、HF 私仓。我们发**临时凭证**（限前缀、限期），你上传后交 **OBS 前缀 + manifest**。

## 为什么只走 OBS

| 理由 | 说明 |
|---|---|
| 可拉 | V100 在生产网内，OBS 直拉；外链/网盘在那边不可达 |
| 可验 | manifest + sha256 逐文件核对，对不上拒跑，不猜 |
| 可控 | 临时凭证只写指定前缀、限期失效，跑完即收 |
| 可追 | 报告里记 `weight_uri`（前缀）+ `weight_digest`（sha256） |

HF 只用于**公开基线**（境内镜像加速），不作为伙伴权重交付通道。

## 交付三步

1. **拿前缀和凭证**：联系 xieyucheng（标题 `【评测对接】<模型名>`），说明模型名和大致体积。我们分配前缀（形如 `obs://<bucket>/eval/partners/<model>/`）并给临时凭证——只能写这个前缀，限期有效。
2. **上传 + 写 manifest**：权重按 task 分头放到子前缀；`manifest.json` 列清每个 task 的子前缀、每个文件的相对路径、字节数、sha256。
3. **交表**：在[对接表单](partner-onboarding.md)第 2 节填 OBS 前缀 + manifest 路径；按 task 分头的逐个列。

manifest 示例（字段以我们随凭证发的模板为准）：

```json
{
  "model": "your-model",
  "created_at": "2026-12-09T00:00:00Z",
  "tasks": {
    "grab_roller": {
      "prefix": "obs://<bucket>/eval/partners/your-model/grab_roller/",
      "files": [
        {"path": "model.safetensors", "bytes": 0, "sha256": "<sha256>"}
      ]
    }
  }
}
```

## 我们会验什么（对不上就拒跑）

| 检查 | 不通过的表现 |
|---|---|
| 前缀可读 | 403 / 404，serve 起不来 |
| manifest 在 | 缺 manifest，直接退回 |
| sha256 对 | 不一致拒跑，不猜、不跳过 |
| task 头齐 | 缺头的 task 排不上 |
| 凭证有效期 | 过期重发，不绕过 |

## 常见打回

- 只给模型名或网盘链接 → 拉不到，退回。
- 传到别的桶/别的前缀 → 凭证没权限，403。
- manifest 只写文件名、没 sha256 → 无法校验，退回。
- 按 task 分头但只交部分头 → 缺头的 task 不跑。

## 相关

- [对接表单（第 2 节：权重）](partner-onboarding.md)
- [伙伴 01：配准交付](tutorial/partner/01-serve-yaml.md)
- [伙伴 02：全量与报告](tutorial/partner/02-full-and-report.md)
