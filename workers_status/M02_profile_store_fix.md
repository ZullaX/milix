# 修复 ProfileStore.swift 3 条编译错误

STATUS: DONE
ROLE: worker-implement
FILES: tilix_for_mac/Sources/MilixCore/Settings/ProfileStore.swift
DONE: 
  1. 删除第36行未使用的 `let name = "Default"` — 赋值后从未读取
  2. 第54行 `Self.decode(Profile, from: path)` → `Self.decode(Profile.self, from: path)` — Swift 泛型类型参数需要 `.self`
  3. 第299行 `saveIndex()` 从 `private static func` 改为 `private func` — 方法体访问了实例属性 `index`，不能有 static
LEFT: 无
FACTS:
  - `encode` 和 `decode` 是 static 泛型方法，在 profile(id:) 中正确调用
  - `saveIndex()` 修改实例属性 `index`，必须是实例方法
  - 仅修改编译错误，不改语义和公共 API
