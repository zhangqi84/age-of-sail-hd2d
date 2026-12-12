# Godot 4 中让贴屏像素人物精灵“站进”HD-2D 场景的技术目录

> 范围：Godot 4.3–4.7，仅 GDScript/着色器，不含 C#/GDExtension。每条结论后附来源；没找到可靠来源的写进“缺口”。
> 阅读提示：本文件按 7 个关键问题分节，每节含 结论 / 引用发现 / 推断 / 缺口。

---

## 关键问题 1：贴屏方式（Billboard）—— `BILLBOARD_ENABLED` vs `BILLBOARD_FIXED_Y` vs 固定直立四边形；倾斜 30–45° 相机下哪种更不像“纸片”；朝相机回倾；透视 vs 正交

### 结论
Godot 4 的 `SpriteBase3D.billboard` 有三档（0 关闭 / 1 全向贴屏 / 2 只绕 Y 轴贴屏）。全向贴屏会让精灵平面垂直于视线，相机俯视 30–45° 时精灵会“后仰”并在影子/地面接触上露馅；Y 轴贴屏保持直立但仍会被透视缩短；社区的两个 HD-2D 示例都干脆不开 billboard，用直立精灵 + 固定俯角相机（20–30°），只在相机绕 Y 旋转时整体转 90° 一档。一旦套自定义 ShaderMaterial，内建 billboard 即失效，必须在 `vertex()` 自己写。

### 引用发现
- `SpriteBase3D.billboard`（默认 `0`）控制精灵是否朝向相机，取值为 `BillboardMode` 枚举；`axis`（默认 `2`，即 Z 轴）决定贴图正面朝向；`fixed_size`（默认 `false`）让精灵不论距离都保持同一屏幕尺寸（“如同相机在 1.0 单位处”），但仍受 FOV / 正交 size 影响 — [Godot 文档 SpriteBase3D](https://docs.godotengine.org/en/stable/classes/class_spritebase3d.html)
- StandardMaterial3D 的 Billboard Mode 三档语义：**Enabled**：“The object's -Z axis will always face the camera's viewing plane”；**Y-Billboard**：X 轴与相机视平面对齐（只绕 Y 转）；**Particle Billboard**：供粒子用，支持 flipbook — [Godot 文档 Standard Material 3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)
- 给 Sprite3D 套自定义空间着色器后，“the billboarding effect is disabled once your custom shader material is applied”，需自己在 `vertex()` 实现，关键行为 `MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);`（Godot 4.2.2 帖子） — [Godot 论坛 Apply shader to Sprite3D](https://forum.godotengine.org/t/apply-shader-to-sprite3d-solved/74562)
- 社区 Sprite3D 贴屏着色器通用模板：`render_mode unshaded, cull_disabled, depth_draw_opaque, depth_prepass_alpha;`，布尔 uniform `y_billboard` 切换：为真时用 `VIEW_MATRIX` 与 `INV_VIEW_MATRIX` 各轴叉积重建 `MODELVIEW_MATRIX` 并保持 Y 轴固定，为假时直接用逆视图矩阵列；随后 `MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);`。作者说明去掉 `unshaded` 即可受光；像素图建议 `uniform sampler2D tex: filter_nearest, source_color;`；要作为 `material_override` 使用并把 Sprite3D 的贴图复制到 `tex` — [Godot Shaders: Billboard Sprite3D Hitflash (Godot 4.x)](https://godotshaders.com/shader/billboard-sprite3d-hitflash-godot-4-x/)
- 开启 billboard 后 `rotation` 对 Sprite3D 不再起作用（“Changing the Sprite3D's rotation doesn't do anything because it's in billboard mode”），有人改用 `look_at()` 又遇到拉伸 — [godotforums: how to rotate a billboard mode sprite3d](https://godotforums.org/d/35489-how-to-rotate-a-billboard-mode-sprite3d)
- 贴屏精灵与墙体相交会被裁切；社区插件 **NoClipBillboardSprite3D**（Godot 4.3）用自定义节点 + 着色器避免贴屏裁切 — [Godot 资产库 NoClipBillboardSprite3D 0.1](https://www.godotengine.org/asset-library/asset/3415)
- 社区示例 **GSansigolo/SimpleHD2D**（Godot 4.1）：角色用 `Sprite3D`（`hframes = 3`、`vframes = 3`），**未开** billboard / shaded / alpha_cut（均为默认值）；相机挂在 `SpringArm3D` 下，变换矩阵旋转部分为 `(1,0,0, 0,0.866025,0.5, 0,-0.5,0.866025)` 即俯角 **30°**，`spring_length = 6.0`；相机绕 Y 只按 `PI/2` 一档 Tween 旋转（`tween_property(self,"rotation:y", self.rotation.y + PI/2, 0.5)`），拉近拉远按整数 `spring_length` 步进；用的是默认透视 `Camera3D` — [GitHub GSansigolo/SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D)（`assets/characters/terra_character_body_3d.tscn`、`assets/characters/player_camera.gd`）
- 社区示例 **PKGaspi/godot-HD2D**（Godot 3.x，`format=2`、`KinematicBody`）：角色用 `AnimatedSprite3D`，`shaded = true`、`alpha_cut = 2`（Opaque Pre-Pass），**未开** billboard；相机 `InterpolatedCamera` 跟随 `Position3D`，变换旋转部分 `(1,0,0, 0,0.939693,0.34202, 0,-0.34202,0.939693)` 即俯角 **20°**，距离约 `(0,1,2)` — [GitHub PKGaspi/godot-HD2D](https://github.com/PKGaspi/godot-HD2D)（`src/character/Player.tscn`、`src/Game.tscn`）
- 多方向精灵的“角度吸附”贴屏着色器：Godot 4.5+ 的 **2.5D Billboard Angle Snapping** 用 `Snap Steps`（8 = 每 45° 一档）把相机相对角度取整，模拟预渲染精灵的离散转向；另有 **2.5d sprite shader**（Godot 4.2 测试，列=角度、行=帧，带 Y-billboard 选项）、**Multi-Directional Billboard Sprite Shader**（默认 8 向，作者注明正上方俯视时角度计算会“变怪”）、**Spatial View-Depending Directional Billboard**（宝可梦式可旋转相机，含 Godot 3/4 两版） — [Godot Shaders 2.5D Billboard Angle Snapping (4.5+)](https://godotshaders.com/shader/2-5d-billboard-angle-snapping-2-5d-shader-spatial-godot-4-5/)、[2.5d sprite shader](https://godotshaders.com/shader/2-5d-sprite-shader/)、[Multi-Directional Billboard Sprite Shader](https://godotshaders.com/shader/multi-directional-sprite-shader/)、[Spatial View-Depending Directional Billboard](https://godotshaders.com/shader/spatial-view-depending-directional-billboard/)
- 正交相机 + 45° 俯角的 3D 像素项目（Godot 4.3）：作者给屏幕加 `sqrt(2.0)` 的 Y 缩放以保持地面/立面比例，但出现抖动；回帖指出 Z 向移动“may not be quantized to the pixel step” — [Godot 论坛 Displaying a Voxel-Based World Pixel-Perfectly](https://forum.godotengine.org/t/displaying-a-voxel-based-world-pixel-perfectly-but-experiencing-jitter/100025)
- 另一个 Enter the Gungeon 式讨论指出那类游戏“tilt the whole world rather than the camera”（倾斜世界而非相机），但发帖人认为这会把物理弄复杂 — [Godot 论坛 Pixel perfect orthographic camera and physics side effects](https://forum.godotengine.org/t/pixel-perfect-orthographic-camera-and-physics-side-effects/47415)

### 推断
- 相机俯角 θ 时：**全向贴屏**让精灵平面垂直于视线，等价于精灵绕 X 后仰 θ，脚底会离开枢轴点所在地面（看起来“躺”或“漂”），阴影也按后仰的平面投，最不像实体；**Y 轴贴屏 / 固定直立**精灵在屏幕上高度被压成 cos θ（30° 约 0.87，45° 约 0.71），但脚底贴地、与建筑同一透视，是两个社区示例的共同选择。
- “朝相机回倾”在 Godot 里就是把直立精灵的 `rotation_degrees.x` 设为相机俯角（或等价地对自定义着色器用全向贴屏但把枢轴放在脚底、`centered = false` / `offset.y` 上移半高）。这样像素高度不被压缩，但真实投影会按后仰平面计算而变长/错位；所以回倾更适合与“斑点影”搭配，不适合与真实投影搭配（见问题 2）。此结论为几何推断，未找到 Godot 专门帖子。
- 相机绕 Y 只按 90° 档位旋转（SimpleHD2D 的做法）是不用 billboard 时规避“侧看成一条线”的最简单办法；若相机需要连续旋转则只能 Y 轴贴屏。
- 透视 vs 正交：Octopath 式画面依赖景深和近大远小，社区 4.x 示例均用透视；正交只在追求“严格像素网格”时出现，而且带来 Z 向量化、`sqrt(2)` 拉伸等额外麻烦。

### 缺口
- 没找到任何 Godot 文章/帖子专门比较 `BILLBOARD_ENABLED` 与 `BILLBOARD_FIXED_Y` 在俯视镜头下的“纸片感”；上面比较来自几何推断。
- 没找到 Godot 社区关于“精灵朝相机回倾（tilt back）”的具体实现帖；Octopath 官方是否这样做也没有一手资料（UE 聚焦文章返回 403，未能读取）。
- `BillboardMode` 枚举值 0/1/2 对应名称来自 StandardMaterial3D 教程与 SpriteBase3D 属性默认值的组合，SpriteBase3D 页面抓取未直接列出枚举名。

---

## 关键问题 2：阴影 —— Sprite3D 投真实阴影（`cast_shadow` / `alpha_cut` / `shaded`）、剪影阴影观感、斑点/接触阴影（Decal 或贴地四边形）、Octopath 式 Godot 示例用哪种

### 结论
要让 Sprite3D 投真实阴影，关键是把 `alpha_cut` 从默认的 `ALPHA_CUT_DISABLED`（普通 alpha 混合，**不能投影**）改成 `ALPHA_CUT_DISCARD`（alpha scissor，最快、无排序问题）或 `ALPHA_CUT_OPAQUE_PREPASS`（更慢但边缘平滑），再保证 `cast_shadow` 开着、灯开 `shadow_enabled`。贴屏精灵投影自 Godot 4.3 起按主相机朝向投（PR #72638），多相机下行为未定义，且 4.4/4.5 存在“相机移动时阴影贴图不刷新”的开放 bug。要保持调色板不被灯光改色，社区建议精灵保持 `shaded = false`、用 `Decal` 画斑点影。

### 引用发现
- `alpha_cut` 四档（默认 `0`）：`ALPHA_CUT_DISABLED` 标准 alpha 混合，透明区正常显示但重叠时有排序问题；`ALPHA_CUT_DISCARD` 只保留全透明或全不透明像素，“Edges look harsh unless screen-space antialiasing is enabled”，无排序问题，即 alpha testing / 1-bit 透明；`ALPHA_CUT_OPAQUE_PREPASS` 把全不透明像素先画进深度预通道，“Slower, but supports translucency and smooth edges with correct sorting”；`ALPHA_CUT_HASH` 按空间确定性阈值丢弃。`alpha_scissor_threshold` 默认 `0.5`；`alpha_antialiasing_mode` 默认 `0`，`alpha_antialiasing_edge` 默认 `0.0`；`render_priority` 只在 `ALPHA_CUT_DISABLED` 时生效且只影响透明体之间排序 — [Godot 文档 SpriteBase3D](https://docs.godotengine.org/en/stable/classes/class_spritebase3d.html)
- 材质透明模式与阴影的关系：**Alpha** 混合“Materials using alpha blending also can't cast shadows”；**Alpha Scissor**“faster to render than Alpha and doesn't exhibit transparency sorting issues”且可投影；**Alpha Hash** 可投影；**Depth Pre-Pass** 排序“*mostly* correct”且可投影。Alpha Antialiasing 两档：Alpha Edge Blend（alpha to coverage）/ Alpha Edge Clip（+ alpha to one），`alpha_antialiasing_edge` 必须低于 scissor 阈值（阈值 0.5 时默认 0.3），建议 MSAA 3D 至少 2× — [Godot 文档 Standard Material 3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)
- 老帖被采纳的答案：把 Sprite3D 的 Alpha Cut 改为 “Opaque pre-pass” 即可投影；仍无影则调 DirectionalLight 的 Bias（该用户设为 0.1）— [Godot 论坛 how to let Sprite3D cast shadow in a 3D world](https://forum.godotengine.org/t/how-to-let-sprite3d-cast-shadow-in-a-3d-world/19450)
- Godot 3.4.1 的旧 Q&A：用 alpha scissor 时第二棵树没阴影，改 opaque pre-pass 才有，但“doubles the draw calls again” — [ask.godotengine.org alpha scissor render problems](https://ask.godotengine.org/123308/alpha-scissor-render-problems)（旧版，4.x 中 alpha scissor 官方已标明可投影，以文档为准）
- 贴屏 + 投影的官方注记：“When billboarding is enabled and the material also casts shadows, billboards will face the camera in the scene when rendering shadows. In scenes with multiple cameras, the intended shadow cannot be determined and this will result in undefined behavior.” — [Godot 文档 SpriteBase3D](https://docs.godotengine.org/en/stable/classes/class_spritebase3d.html)
- 上述行为来自 **PR #72638 “Fix shadows for billboarded Sprite3D's”**（2024-02-13 合并，里程碑 4.3）：把主相机变换传入着色器（`SceneData.main_cam_inv_view_matrix`，着色器内建 `MAIN_CAM_INV_VIEW_MATRIX`），阴影通道里贴屏也朝主相机；BastiaanOlij 反对称分屏/XR 会坏，Calinou 要求加文档警告，建议多视口时用不同层的多个 Sprite3D。修复的是 #69026 “Weird shadows on Quad/Plane/Sprite3D with billboarding enabled” 与 #41420 “Shadows for Sprite3D with Billboard enabled always face the Vector3(0,0,0) rotational degree angle” — [GitHub PR #72638](https://github.com/godotengine/godot/pull/72638)、[#69026](https://github.com/godotengine/godot/issues/69026)、[#41420](https://github.com/godotengine/godot/issues/41420)
- **开放 bug #106892**（4.4.1 与 4.5.dev4，Forward+）：OmniLight3D/SpotLight3D 下，相机移动/旋转时贴屏 Sprite3D 的阴影贴图不更新，直到精灵自己动；精灵还会穿过自己的影子形成黑斑。临时解法：每帧给精灵 0.0001 单位的微小位移或 0.000001 弧度的局部 Y 微旋以让阴影缓存失效 — [GitHub issue #106892](https://github.com/godotengine/godot/issues/106892)
- 旧 bug #45147（3.2.3）：`shaded` + billboard + Opaque Pre-Pass 的精灵出现自阴影条纹；clayjohn 建议调 shadow bias，作者认为不满意；Calinou 指出接触阴影在 4.0 移除 — [GitHub issue #45147](https://github.com/godotengine/godot/issues/45147)
- `Light3D` 阴影参数：`shadow_enabled` 默认 `false`（“significant performance cost”）；`shadow_bias` 默认 `0.1`，太小出“shadow acne”、太大出“peter-panning”；`shadow_normal_bias` 默认 `2.0`，沿法线偏移采样减少自阴影；`shadow_blur` 默认 `1.0`，可掩盖低分辨率阴影贴图的像素感但高值影响性能并发颗粒；`shadow_opacity` 默认 `1.0`，低于 1 让光透过阴影做廉价 GI 假象；`shadow_reverse_cull_face`；`light_angular_distance` 默认 `0.0`（太阳约 0.5，>0 启用 PCSS 软影，“noticeable performance cost”，仅 Forward+）；`shadow_caster_mask` — [Godot 文档 Light3D](https://docs.godotengine.org/en/stable/classes/class_light3d.html)
- `DirectionalLight3D`：`directional_shadow_mode` 默认 `2`（`SHADOW_PARALLEL_4_SPLITS`，最慢；`SHADOW_ORTHOGONAL` 最快但近处更模糊）；`directional_shadow_max_distance` 默认 `100.0`；`directional_shadow_fade_start` 默认 `0.8`；`directional_shadow_blend_splits` 默认 `false`；`directional_shadow_pancake_size` 默认 `20.0` — [Godot 文档 DirectionalLight3D](https://docs.godotengine.org/en/stable/classes/class_directionallight3d.html)
- SimpleHD2D 的灯光设置：`DirectionalLight3D` `shadow_enabled = true`、`shadow_opacity = 0.72`、`shadow_blur = 3.66`；角色 Sprite3D 保持默认（不投影、不受光），阴影只由 GridMap 场景几何体产生 — [GitHub GSansigolo/SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D)（`levels/castle_level.tscn`）
- 想要“角色有地面阴影但调色板不变色”的 4.2.1 帖子：只有把地面 Sprite3D 开 `shaded` 阴影才落上去，却把精灵颜色也改了；回复建议“use a decal under the player”，“achieves the same effect apart from needing to draw the shadow yourself” — [Godot 论坛 How to use DirectionalLight3d to cast a shadow onto a Sprite3d without compromising color consistency](https://forum.godotengine.org/t/how-to-use-directionallight3d-to-cast-a-shadow-onto-a-sprite3d-without-compromising-color-consistency/75930)
- `Decal` 节点：`size` 默认 `Vector3(2,2,2)`；`texture_albedo` 的 alpha 作遮罩；`modulate` 默认白（alpha 只影响 albedo）；`albedo_mix` 默认 `1.0`；`upper_fade`/`lower_fade` 默认 `0.3`；`normal_fade` 默认 `0.0`（>0 有小开销）；`distance_fade_*`；`cull_mask`。限制：**仅 Forward+ 与 Mobile，Compatibility 不支持**；Mobile 每个网格最多 8 个贴花，超出会闪；贴花不能改变材质透明度；滤镜由项目设置 `rendering/textures/decals/filter` 全局决定；硬表面贴花建议 `upper_fade`/`lower_fade` 设 0 且 Y 尺寸尽量小以利剔除 — [Godot 文档 Decal](https://docs.godotengine.org/en/stable/classes/class_decal.html)
- 想做“像素化阴影”：Godot 不开放阴影计算，光照函数里只有 `ATTENUATION`；回帖建议局部用 decal 或光照 cookie 伪造 — [Godot 论坛 Shader for pixelated shadows? (3D)](https://forum.godotengine.org/t/shader-for-pixelated-shadows-3d/115691)
- 想做纸片马力欧式受光贴屏时，用于投影的独立网格（shadows only）与贴屏重合，贴屏自己也会接到该阴影；建议法线贴图或拆层 — [Godot 论坛 Lighting on a billboard](https://forum.godotengine.org/t/lighting-on-a-billboard/7409)

### 推断
- 推荐组合 A（真实剪影）：`Sprite3D.alpha_cut = ALPHA_CUT_DISCARD`、`texture_filter = NEAREST`、`cast_shadow = SHADOW_CASTING_SETTING_ON`、`shaded = false`（接光但不改色靠影子，而非靠自身受光）；配 `DirectionalLight3D.shadow_enabled = true`，调 `shadow_bias`/`shadow_normal_bias` 去自阴影。像素人物在倾斜太阳下会投出一张**被拉斜的剪影**（人形轮廓铺在地上），这正是“纸片”感的来源之一——剪影方向永远随精灵朝向而非真实体积。
- 推荐组合 B（斑点影）：精灵不投影，脚下放 `Decal`（圆形渐变 alpha，`modulate` 偏暗、`albedo_mix` 1.0、`upper_fade/lower_fade` 小）或一个 `MeshInstance3D` 四边形（`QuadMesh` 贴地、Unshaded + Alpha 混合、`no_depth_test` 不开，Y 略高于地面）。斑点影不随光源方向变化，但永远“粘”在脚底，贴地接触感最强；Compatibility 渲染器下只能用四边形方案。
- 组合 C（两者叠加）：Octopath 的观感像是真实投影 + 柔和边缘；在 Godot 可用 `shadow_blur` 1.5–3 把剪影边缘化开、再叠一个很淡的斑点影补接触感。SimpleHD2D 的 `shadow_blur = 3.66`、`shadow_opacity = 0.72` 可作起点。
- 若用 Y 轴贴屏 + 真实投影，必须在 4.3+（PR #72638 之前投影朝向是错的），并注意 #106892：相机移动但角色静止时影子不更新 —— HD-2D 相机常跟随角色，角色不动相机也不动，所以问题多在镜头拉近/过场旋转时出现；可按 issue 中的做法每帧给精灵加极小抖动，或干脆不用贴屏（固定直立 + 90° 档位相机）。
- `ALPHA_CUT_OPAQUE_PREPASS` 比 `DISCARD` 多一个几何通道，角色数量多（港口 NPC）时优先 `DISCARD`。

### 缺口
- 没找到 Octopath 官方（Acquire/Square Enix）关于角色阴影是“真实剪影还是斑点”的一手技术说明；UE 聚焦文章 403 未读到。
- 没找到 Godot 社区关于“剪影阴影 vs 斑点影”在 HD-2D 下的并排对比截图。
- `GeometryInstance3D.cast_shadow` 的枚举值名称（`SHADOW_CASTING_SETTING_OFF/ON/DOUBLE_SIDED/SHADOWS_ONLY`）只在 Light3D 文档的 `shadow_reverse_cull_face` 说明里间接出现，未单独核对该页。

---

## 关键问题 3：给精灵打光 —— `shaded` Sprite3D 受 DirectionalLight3D；像素法线贴图（生成工具）；四边形上的边缘光/菲涅耳；“假”渐变光；成本收益

### 结论
`shaded = true` 会让环境中的 Light3D 影响精灵，但对纯像素调色板来说往往等于“整体变色”（社区嫌弃点），且与 billboard + 阴影组合时有自阴影历史问题。Sprite3D 本身**没有**法线贴图属性，想要法线光照必须换成 `MeshInstance3D(QuadMesh)` + 自定义 spatial 着色器（自己处理贴屏、帧 UV、法线采样），法线图可用 Laigter 等从像素图生成，注意 Godot 需要 Y 向上（OpenGL 式）。边缘光可用 StandardMaterial3D 的 Rim（受光才亮）或着色器菲涅耳。

### 引用发现
- `shaded`（默认 `false`）：“When enabled, lights in the Environment affect the sprite.” `modulate` 可“simulating ambient light”，但与 2D 不同不支持 >1.0 的值；若设了 `material_override`，必须用顶点色作 albedo 否则 `modulate` 失效（BaseMaterial3D 开 `vertex_color_use_as_albedo`；ShaderMaterial 在 `fragment()` 加 `ALBEDO *= COLOR.rgb;`） — [Godot 文档 SpriteBase3D](https://docs.godotengine.org/en/stable/classes/class_spritebase3d.html)
- 着色模式：Unshaded 不算光照直接输出 Albedo；Per-Pixel 逐像素；Per-Vertex 逐顶点插值，可提升低端/移动端性能。**Rim**：模拟微绒毛散射，“actually takes light into account”——没有光就没有边缘光；Rim 大小随粗糙度变化；Tint 0 用灯色、1 用 albedo 色 — [Godot 文档 Standard Material 3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)
- 开 `shaded` 的直接副作用：4.2.1 用户为了让地面精灵接影子而开 `shaded`，结果“altering the coloration of the sprite”，无法守住调色板 — [Godot 论坛 75930](https://forum.godotengine.org/t/how-to-use-directionallight3d-to-cast-a-shadow-onto-a-sprite3d-without-compromising-color-consistency/75930)
- PKGaspi/godot-HD2D 的角色 `AnimatedSprite3D` 开了 `shaded = true` 与 `alpha_cut = 2`（Godot 3 项目），并做了昼夜循环（`DayCycle.gd`、黎明/白天/黄昏/夜晚四套 `SkyColors` 资源）让精灵随环境光变色 — [GitHub PKGaspi/godot-HD2D](https://github.com/PKGaspi/godot-HD2D)
- Sprite3D 没有法线贴图通道：一旦加 material override，Sprite3D 自己的材质设置失效，要法线必须自定义材质；CanvasTexture 不能用于 3D，AnimatedSprite3D 的法线需 material override — [godotforums 22620](https://godotforums.org/d/22620-how-do-i-attach-a-normal-map-to-a-sprite3d-texture)、[godotforums 40899](https://godotforums.org/d/40899-normal-maps-for-animatedsprite3d)
- Godot 4.2 论坛给出的 QuadMesh 法线精灵着色器（gertkeno）：
  ```glsl
  shader_type spatial;
  uniform sampler2D diffuse: source_color, repeat_disable;
  uniform sampler2D normal_map: source_color, hint_normal;
  uniform uint frame = 0;
  uniform uint h_frames = 1;
  uniform uint v_frames = 1;
  void vertex() {
      vec2 uv_mod = 1.0 / vec2(float(h_frames), float(v_frames));
      float uv_off_x = uv_mod.x * float(frame % h_frames);
      float uv_off_y = uv_mod.y * float(frame / h_frames);
      UV = UV * uv_mod + vec2(uv_off_x, uv_off_y);
  }
  void fragment() {
      vec4 color = texture(diffuse, UV);
      if (color.a <= 0.0) { discard; }   // alpha scissor
      ALBEDO = color.rgb;
      ALPHA = color.a;
      NORMAL = texture(normal_map, UV).rbg;
  }
  ```
  前提是法线图是与 albedo 完全对齐的精灵表；帧号要由脚本或 AnimationPlayer 驱动 `frame` uniform；作者承认“will be harder to use than your animated sprite 3d”。帖中还提到 NeriSal 的 “Normal-Maps-for-Sprite3D-Plugin”（`Sprite3DwNormals` 节点），但有人反映加 material override 后贴图不显示、无人解答 — [Godot 论坛 3D Sprites Normal mapping](https://forum.godotengine.org/t/3d-sprites-normal-mapping/79106)
- Godot Shaders 上的 **Sprite3D normal maps + billboard**（CC0，2025-12-31，4.x）：用 `QuadMesh` 2×2；uniform `diffuse`（`source_color, filter_nearest`）、`normal_map`（`source_color, hint_normal`）、`frame/h_frames/v_frames`、`enable_billboard`/`enable_Ybillboard`；`vertex()` 做帧 UV 与两种贴屏并设 `MODELVIEW_NORMAL_MATRIX`；`fragment()` alpha ≤ 0 即 `discard`，`NORMAL = ....rbg`。坑：两个贴屏开关同时为真则都不生效；`frame` 需自行同步；直接写 `NORMAL` 而非 `NORMAL_MAP` 且做了 `.rbg` 换轴，不解码法线，光照可能不对；丢弃阈值硬编码 0，半透明边缘会漏 — [Godot Shaders Sprite3D normal maps + billboard](https://godotshaders.com/shader/sprite3d-normal-maps-billboard/)
- 法线图生成工具：Laigter 从亮度估深度，SpriteIlluminator / SpriteLamp 基于手绘高度或烘焙 3D 法线；Laigter 开发者说明 Pixelated/Toon 预览“only for visualization… cannot be exported with the map”，像素效果靠 Godot 关贴图滤波实现；“for using with godot, remember to invert the y axis of the normal maps!”；有人因 SpriteIlluminator 缺 Y 翻转选项改用 Laigter，另有人说 SpriteIlluminator 导出前可翻 Y（互相矛盾，需自验） — [Laigter itch.io 评论](https://azagaya.itch.io/laigter/comments?before=51)
- 法线约定：“Godot and most OpenGL engines expect Y-up (OpenGL)”，上下光照反了就翻绿通道 — [wayline.io Normal Map Generator](https://www.wayline.io/normal-map-generator)
- 2D 侧的法线贴图原理与注意（法线只影响受光面；建议配暗 CanvasModulate） — [GDQuest Lighting with 2D normal maps](https://gdquest.com/tutorial/godot/2d/lighting-with-normal-maps/)
- 像素级赛璐璐法线着色（4.3，canvas_item `light()`）：在吸附后的 UV 采样法线，再把光强分成几档；思路可移植到 3D 但代码不能直接用 — [Godot 论坛 Pixel perfect cell shading with normal maps](https://forum.godotengine.org/t/pixel-perfect-cell-shading-with-normal-maps/103199)
- 老问题“贴屏行星怎样只亮朝阳面”：没有内建简法，只能自定义着色器 — [Godot 论坛 is there a way of making a sprite in 3D that always faces the player](https://forum.godotengine.org/t/is-there-a-way-of-making-a-sprite-in-3d-that-always-faces-the-player/25093)

### 推断
- 成本收益排序（低→高）：
  1. `shaded = false` + 只靠阴影/斑点影 + `modulate` 做场景级环境色（最廉价，守得住调色板，SimpleHD2D 做法）；
  2. `shaded = true`（Per-Pixel）让精灵随昼夜/室内灯变暗（PKGaspi 做法）——一盏方向光下精灵整体同亮度，不会有体积感，只有“融入环境”感；
  3. StandardMaterial3D Rim 或着色器菲涅耳（`pow(1.0 - dot(NORMAL, VIEW), k)`）给直立四边形加边缘光——对正对相机的平面，`dot(NORMAL, VIEW)` 几乎处处相同，菲涅耳在贴屏精灵上基本是均匀提亮，**作用有限**，需用 alpha 边缘距离而非几何法线来做“轮廓光”（推断，未找到 Godot 专门实现）；
  4. 法线精灵：每帧两张对齐图 + 自定义 QuadMesh 着色器，放弃 AnimatedSprite3D 的便利，美术工作量翻倍；收益是人物在侧光下有体积阴影，是 Octopath 式“站进场景”最有效也最贵的一招。
- 法线精灵要用 `NORMAL_MAP` + `NORMAL_MAP_DEPTH` 而非直接写 `NORMAL`，并让 `normal_map` 用 `hint_normal` 而非 `source_color`（社区两份代码都存在这个可疑点，需自测）。

### 缺口
- 没找到 Godot 4 中为贴屏像素精灵实现“轮廓边缘光”的现成着色器；上文菲涅耳局限为推断。
- 没找到基于高度/剪影“自动”生成像素法线图的 Godot 内置或插件方案（只有外部工具 Laigter/SpriteIlluminator）。
- 没找到 Dead Cells / Eastward 的法线光照写作在 Godot 中的复刻资料（本次搜索未命中）。

---

## 关键问题 4：运动与动画手感 —— 像素吸附 vs 平滑移动；精灵纹素与环境纹素匹配（`pixel_size`）；亚像素闪烁（nearest、关 mipmap）；帧率、按位移推帧、起伏、脚步尘土、转向挤压

### 结论
Godot 侧可查证的只有：`pixel_size`（默认 0.01，即 1 纹素 = 1 cm）决定精灵在世界里的纹素尺寸；`texture_filter` 默认 3（nearest+mipmap 类）要改成纯 nearest；3D 像素吸附在 Godot 没有现成方案，社区做法是把相机吸附到纹素网格并用 SubViewport 低分辩渲染，仍普遍遇到抖动；4.4 新增的 3D 物理插值能消除物理驱动的抖动但要求所有移动在物理帧内。按位移推帧、脚步尘土、转向挤压这些“手感”技巧没找到 Godot 专门资料。

### 引用发现
- `pixel_size` 默认 `0.01`：“The width of one pixel on the sprite, used to scale it in 3D”；`texture_filter` 默认 `3`，“Linear filtering can cause edge artifacts, especially on opaque textures. Use transparent or matching edge colors to reduce them” — [Godot 文档 SpriteBase3D](https://docs.godotengine.org/en/stable/classes/class_spritebase3d.html)
- SimpleHD2D 项目设置 `rendering/textures/canvas_textures/default_texture_filter=0`（2D 默认 nearest），角色 3×3 精灵表用 `AnimationPlayer` 以 `step = 0.15`（约 6.7 fps）循环 3 帧走路 — [GitHub GSansigolo/SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D)（`project.godot`、`terra_character_body_3d.tscn`）
- PKGaspi/godot-HD2D 项目设置 `quality/filters/use_nearest_mipmap_filter=true`、`quality/shadows/filter_mode=2`；`SpriteFrames` 中 `run` 4 帧 `speed = 7.0`、`iddle`/`jump` `speed = 5.0` — [GitHub PKGaspi/godot-HD2D](https://github.com/PKGaspi/godot-HD2D)（Godot 3 项目）
- 3D 像素吸附（类 t3ssel8r 风格）：作者把相机世界位置吸附到纹素网格、再用吸附误差偏移渲染纹理，仍有“pixel creep/swimming”；另一帖静止物体也抖，需要调整相机平移 — [godotforums Subpixel snapping in a 3D pixel art game](https://godotforums.org/d/36180-subpixel-snapping-in-a-3d-pixel-art-game)、[godotengine.org Q&A 97389](https://godotengine.org/qa/97389/for-game-rendered-low-resolution-would-make-subpixel-camera)
- 体素像素项目（4.3）：SubViewport 2560×1018（画布 8 倍）→ 用 `TextureRect`（而非 `SubViewportContainer`）nearest 缩小，“The key was using TextureRect instead of SubViewportContainer”，得到“almost pixel-perfect”；回帖建议 Z 向按 `sqrt(2)` 步进、或移动网格而非相机 — [Godot 论坛 100025](https://forum.godotengine.org/t/displaying-a-voxel-based-world-pixel-perfectly-but-experiencing-jitter/100025)
- SubViewport 低分辨率渲染会“lose detail at range”，有人建议直接对像素资产用 nearest 而不是整屏低分辨率 — [Godot 论坛 How to adjust subviewport to work with pixel art assets](https://forum.godotengine.org/t/how-to-adjust-subviewport-to-work-with-pixel-art-assets/51422)
- Godot 4.4 新增 3D 物理插值（之前仅 2D），在上一物理位置与当前位置间生成中间帧以减少抖动；文档警告“If you attempt to set the transform of interpolated objects outside the physics tick, the calculations for the interpolated position will be incorrect, and you will get jitter”，Tween/动画/导航也要在物理帧内驱动 — [Godot 4.4 文档 Using physics interpolation](https://docs.godotengine.org/en/4.4/tutorials/physics/interpolation/using_physics_interpolation.html)、[DevClass Godot 4.4 released](https://devclass.com/2025/03/05/godot-4-4-released-open-source-game-engine-adds-jolt-physics-net-8-and-more/)
- 4.4.1 仍有插值相关抖动个案（RigidBody3D 上钉 SoftBody） — [Godot 论坛 124769](https://forum.godotengine.org/t/jitter-with-softbody-pinned-to-rigidbody-with-physics-interpolation-enabled/124769)
- 2D 侧经验（供类比）：Camera2D 平滑把位置落在小数像素导致闪烁，缩放会放大抖动；Godot 4.3 的两项 Snap 2D 设置提示不要同时开 — [bugnet.io](https://bugnet.io/blog/fix-godot-camera-2d-smoothing-jitter-on-zoom)、[Godot 论坛 Pixel art jittering](https://forum.godotengine.org/t/pixel-art-jittering/75305)

### 推断
- 纹素匹配：若场景贴图按“1 格 = 1 米、每格 N 纹素”制作，则精灵应设 `pixel_size = 1.0 / N`，并让精灵图的像素密度与建筑贴图一致，否则人物与墙面纹素大小不一会立刻露出“贴纸”感。
- 对 HD-2D（透视 + 景深 + 发光）来说，严格整屏像素吸附不是必需——Octopath 本身就是高分辨率渲染低分辨率精灵；更务实的做法是：精灵 `texture_filter = TEXTURE_FILTER_NEAREST`（不带 mipmap）、导入时关 mipmap、保持相机到角色距离恒定（SpringArm 定长）使精灵纹素在屏幕上接近整数倍，移动用平滑（物理插值）而非吸附。
- 走路帧率：两个示例分别约 6.7 fps 与 7 fps，属于 16 位时代节奏；“按位移推帧”在 Godot 可用 `AnimatedSprite3D.speed_scale` 与实际速度挂钩或自行累计位移后 `frame += 1`，属于常规实现，未见专门资料。

### 缺口
- 没找到 Godot 4 中“按位移推进步行帧”“脚步尘土 GPUParticles3D”“转向挤压（squash）”“垂直起伏”的专门教程或项目；需按常规方式自做。
- godotforums 36180 帖正文抓取失败，只拿到搜索摘要；具体吸附代码未核对。
- 没找到官方对“Sprite3D 关 mipmap”的专门说明；`texture_filter` 枚举各值（如 `TEXTURE_FILTER_NEAREST` = 0）未在本次抓取里逐一核对。

---

## 关键问题 5：帮助融合的后处理 —— 移轴景深（`CameraAttributesPractical`/Physical）、发光、暗角、调色，以及它们与像素精灵的交互

### 结论
Godot 4 的景深在 `CameraAttributes` 资源（`CameraAttributesPractical` 近/远模糊或 `CameraAttributesPhysical` 物理参数）而不在 Environment，仅 Forward+ 与 Mobile 支持；内建 DoF 不能做“上下带状”移轴，社区用屏幕空间着色器实现。发光靠 `Environment` 的 Glow（阈值或 bloom），色彩用 Tonemap + Adjustments/LUT，暗角一般用 `canvas_item` 全屏着色器。SimpleHD2D 的实际参数可直接作起点。

### 引用发现
- `CameraAttributesPractical`：`dof_blur_far_enabled`（默认 `false`）、`dof_blur_far_distance`（`10.0`）、`dof_blur_far_transition`（`5.0`，负值为物理缩放）、`dof_blur_near_enabled`（`false`）、`dof_blur_near_distance`（`2.0`）、`dof_blur_near_transition`（`1.0`）、`dof_blur_amount`（`0.1`，“Higher values look blurrier but cost more to render”）、`auto_exposure_*`。“Depth of field blur is only supported in the Forward+ and Mobile rendering methods, not Compatibility”；`Viewport.transparent_bg = true` 的视口不支持 DoF；自动曝光仅 Forward+ — [Godot 文档 CameraAttributesPractical](https://docs.godotengine.org/en/stable/classes/class_cameraattributespractical.html)
- 景深住在 CameraAttributes；`CameraAttributesPhysical` 由对焦距离、焦距、光圈算景深；大模糊可能要调高级项目设置里的 depth of field 质量；给 Camera3D 单独指定 CameraAttributes 后编辑器视口不预览 DoF（除非预览该相机）。Glow：Compatibility 下 Levels/Normalized/Strength/Blend Mode/Mix/Map/Map Strength 被隐藏；需 HDR Threshold < 1.0 或 Bloom > 0 才可见；Blend Mode 有 Additive/Screen/Softlight(默认)/Replace/Mix；4.2 起 Forward+/Mobile 可开 HDR 2D。Tonemap：Linear/Reinhard/Filmic/ACES/AgX。Adjustments 在 tonemap 之后：Brightness/Contrast/Saturation，1D 渐变或 3D LUT（Texture3D，Horizontal slices 33）。SSAO：Forward+ 与 Compatibility（4.6 起简化版）；SSIL、SDFGI 仅 Forward+ — [Godot 文档 Environment and post-processing](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html)
- 内建 DoF 做不出移轴：某着色器作者指出“Godot's built-in DOF blur for near and far doesn't always work at certain angles”，俯视时近模糊尤其吃力；其“Depth based Tilt-shift”用全屏四边形读深度、需代码更新焦点；另有简化的 `canvas_item` 版只模糊屏幕上下带（limit/blur/intensity 参数） — [Godot Shaders Depth based Tilt-shift](https://godotshaders.com/?p=6372)、[Tilt-Shift Shader](https://godotshaders.com/shader/tilt-shift-shader/)
- 自定义 DoF 的注意：“DOF may not be applied to objects that use shader materials due to the esoteric ways in which Godot renders objects”（Dynamic Depth of Field，4.1） — [Godot Shaders Dynamic Depth of Field](https://godotshaders.com/shader/dynamic-depth-of-field/)
- 读深度做后处理要 Forward+/Mobile，Compatibility 的深度范围不同 — [Godot 文档 Advanced post-processing](https://docs.godotengine.org/de/4.3/tutorials/shaders/advanced_postprocessing.html)
- SimpleHD2D 实际参数：`Environment` `tonemap_mode = 2`（Filmic）、`ssil_enabled = true`、`glow_enabled = true`、`glow_bloom = 0.05`、`glow_blend_mode = 0`（Additive）、背景为 Panorama 天空；`CameraAttributesPractical` `dof_blur_far_enabled = true`、`dof_blur_far_distance = 28.43`、`dof_blur_amount = 0.09`（近模糊未开）；暗角是挂在相机下的 `ColorRect` 上的 `canvas_item` 着色器：`uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;`，`vignette(uv)`：`uv *= 1.0 - uv.xy; float v = uv.x*uv.y*15.0; return pow(v, vignette_intensity * vignette_opacity);`，`vignette_intensity = 0.4`、`vignette_opacity = 0.5` — [GitHub GSansigolo/SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D)（`levels/castle_level.tscn`、`assets/camera_attributes/new_camera_attributes_practical.tres`、`assets/characters/Vignette.gdshader`）
- HD-2D 风格定义：结合动态光照、景深、移轴形成立体模型（diorama）感 — [Wikipedia HD-2D](https://en.wikipedia.org/wiki/HD-2D)

### 推断
- 与像素精灵的交互：DoF 是屏幕空间按深度模糊，角色若在对焦距离内保持锐利、远处建筑模糊，反而**强化**“角色是立体场景中的实物”；但只开远模糊、把 `dof_blur_far_distance` 放在角色后方若干米（SimpleHD2D 为 28 m、相机距 6 m）即可，近模糊在俯视下易把前景地面糊成一片。
- Glow 的 Additive/低 `glow_bloom` 会让高亮像素“晕开”，像素边缘变软；若要守住像素硬边应用 HDR 阈值而非 bloom，或把 `glow_hdr_threshold` 留给自发光材质（灯、火）。
- 处理顺序（Godot 固定）：3D 场景 → 景深 → Glow/Tonemap → Adjustments；暗角与移轴若用 `canvas_item` 全屏着色器则在最后、在 UI 层之下自行安排。
- 若项目需 Compatibility 后备（低端 Mac/集显），DoF、Decal、SSIL 全部不可用，需提前准备降级路径。

### 缺口
- `rendering/camera/depth_of_field/*` 项目设置（bokeh 形状/质量/抖动）的确切名称与默认值未能从 ProjectSettings 页抓到（页面过长）。
- 没找到对“像素精灵 + 景深”质量的专门评价或对比图。

---

## 关键问题 6：已知 Godot HD-2D 项目/教程/插件及其角色设置

### 结论
公开可查的 Godot HD-2D 示例很少且都偏“视觉测试”：GSansigolo/SimpleHD2D（4.1，有配套 13 分钟视频“HD-2D Style in Godot 4.1”）与 PKGaspi/godot-HD2D（Godot 3）。两者角色都是**不贴屏的直立精灵**；前者精灵不受光不投影、全靠环境与后处理，后者 `shaded + Opaque Pre-Pass`。其余是零件级资源：贴屏着色器、法线精灵着色器、防裁切插件、SubViewport 套 Sprite2D 的着色器变通方案。

### 引用发现
- **GSansigolo/SimpleHD2D**（Godot 4.1）：“implements some of the key elements of Octopath Traveler style”；结构：`GridMap`（`cell_size = Vector3(1,1,1)`，MeshLibrary 由墙/地/地毯/门方块构成）+ `CharacterBody3D` 角色（`Sprite3D` 3×3 帧、胶囊碰撞、`AnimationPlayer` walk）+ `SpringArm3D`（30° 俯角、长 6）下挂 `Camera3D` 与暗角 `ColorRect` + `DirectionalLight3D`（影、opacity 0.72、blur 3.66）+ `WorldEnvironment`（Filmic、SSIL、Glow bloom 0.05、远景深 28.43/0.09） — [GitHub GSansigolo/SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D)
- 配套视频：“HD-2D Style in Godot 4.1”，约 12:57，章节含 Pixel Art Player、Level Design Elements、Light, Shadow and World Environment、Bloom Settings、Depth of Field Settings、Vignette、God Rays — 搜索结果仅给出标题与章节，未拿到直链（见缺口）
- **PKGaspi/godot-HD2D**：“Godot code for a HD2D visual test scene. Inspired by the looks of Octopath Traveller.”；`AnimatedSprite3D` `shaded = true`、`alpha_cut = 2`；20° 俯角 `InterpolatedCamera`；状态机（Iddle/Run/Air）；昼夜循环 — [GitHub PKGaspi/godot-HD2D](https://github.com/PKGaspi/godot-HD2D)
- **calham21/3DSpritesWithShadersDemo**：“As of Godot 4.2, shaders do not work on Sprites3D as they would with Sprites2D”，变通是把 `Sprite2D` 放进 `SubViewport`，再把视口贴图贴到贴屏平面上 — [GitHub calham21/3DSpritesWithShadersDemo](https://github.com/calham21/3DSpritesWithShadersDemo)
- **PlayableDesign/PrototypeSprite3D**（需 4.5+）：按真实世界尺寸创建 Sprite3D 并生成占位图 — [GitHub PlayableDesign/PrototypeSprite3D](https://github.com/PlayableDesign/PrototypeSprite3D)
- **NoClipBillboardSprite3D**（4.3）防贴屏裁切 — [Godot 资产库 3415](https://www.godotengine.org/asset-library/asset/3415)
- Godot Shaders 的 Sprite3D 标签页列有：Sprite3D Color Swap & Rainbow、Sprite3d outline shader with twinkle (Support Billboard)、Sprite3D normal maps + billboard (4.x)、Sprite3d outline working billboard、Billboard Sprite3D Hitflash (4.x)、Billboard Sprite3D Sway (4.0) 等 — [Godot Shaders sprite3d 标签](https://godotshaders.com/shader-tag/sprite3d/)
- 论坛可行性讨论：“a 3D world with 'standing' 2D sprites is not very hard to implement”，难在整套效果与内容量 — [Godot 论坛 16380](https://forum.godotengine.org/t/is-godot-able-to-create-octopath-travelers-hd2d-style-and-how-difficult-would-it-be/16380)
- 像素级 3D 轮廓/高光后处理着色器（给低分辨率 3D 场景加像素风描边） — [Godot Shaders 3D Pixel art outline & highlight](https://godotshaders.com/shader/3d-pixel-art-outline-highlight-post-processing-shader/)

### 推断
- 两个示例都回避了 billboard，说明“直立精灵 + 固定俯角 + 档位旋转相机”是 Godot 社区做 HD-2D 的默认路径；想要真实投影则沿 PKGaspi 的 `alpha_cut = 2`（或 4.x 更快的 `ALPHA_CUT_DISCARD`）。
- 要在角色上做任何着色器效果（受击闪白、描边、法线），都得接受“失去内建 billboard，要自己写 `vertex()`”这一代价，或者改用 QuadMesh。

### 缺口
- “HD-2D Style in Godot 4.1” 视频的 YouTube 直链与频道名未找到（搜索只返回聚合页标题）；推测与 SimpleHD2D 同作者，未证实。
- 没找到使用 Godot 的商业/成熟 HD-2D 游戏公开源码；也没找到专门的 HD-2D Godot 插件。
- Octopath 的 UE 聚焦文章返回 403，无法引用其对角色渲染的一手说法。

---

## 关键问题 7：桌面（Windows/macOS）性能备注，移动端作脚注

### 结论
与本题相关的显著开销依次是：实时阴影本身（`shadow_enabled`）、PCSS 软影（`light_angular_distance > 0`）、4 分割方向光阴影、`ALPHA_CUT_OPAQUE_PREPASS` 的额外通道、景深 `dof_blur_amount` 增大、SSIL；Decal、`shadow_blur`、`normal_fade` 为小到中等开销。桌面 Forward+ 全部可用；Mobile 渲染器失去 PCSS/SSIL/自动曝光并限制每网格 8 个贴花；Compatibility 失去 DoF 与 Decal。

### 引用发现
- `shadow_enabled`：“significant performance cost”；`shadow_blur` 高值“can hurt performance and make shadows grainy”；`light_size > 0` 与 `light_angular_distance > 0` 启用 PCSS 有可感知开销，方向光 PCSS 仅 Forward+，点/聚光 PCSS 仅 Forward+/Mobile — [Godot 文档 Light3D](https://docs.godotengine.org/en/stable/classes/class_light3d.html)
- `SHADOW_PARALLEL_4_SPLITS`（默认）最慢，`SHADOW_ORTHOGONAL` 最快；`directional_shadow_blend_splits` 有中等开销；`directional_shadow_max_distance` 越大细节与性能越差 — [Godot 文档 DirectionalLight3D](https://docs.godotengine.org/en/stable/classes/class_directionallight3d.html)
- 透明模式：Disabled 最快；Alpha 慢且不能投影；Alpha Scissor 比 Alpha 快；Depth Pre-Pass 更慢（SpriteBase3D 文档亦称 `ALPHA_CUT_OPAQUE_PREPASS` “Slower”）；Per-Vertex 着色可提升低端性能 — [Godot 文档 Standard Material 3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)、[SpriteBase3D](https://docs.godotengine.org/en/stable/classes/class_spritebase3d.html)
- `dof_blur_amount` 越高越费；DoF 不支持 Compatibility — [Godot 文档 CameraAttributesPractical](https://docs.godotengine.org/en/stable/classes/class_cameraattributespractical.html)
- Decal：不支持 Compatibility；Mobile 每网格最多 8 个贴花；`normal_fade > 0` 小开销；`distance_fade_enabled` 可在远处剔除 — [Godot 文档 Decal](https://docs.godotengine.org/en/stable/classes/class_decal.html)
- SSIL/SDFGI 仅 Forward+；Glow 的 Upscale Mode 仅 Forward+/Mobile 有效；SSAO 在 Compatibility 自 4.6 起有简化版 — [Godot 文档 Environment and post-processing](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html)
- 把贴屏当作“动画材质”以每帧使阴影缓存失效的修法会“hurting performance in fixed-view scenes such as 2D-style games with many sprites”（#106892 评论对比两种修法） — [GitHub issue #106892](https://github.com/godotengine/godot/issues/106892)

### 推断
- 港口场景若有几十个 NPC 都投真实阴影，优先 `ALPHA_CUT_DISCARD` + `SHADOW_PARALLEL_2_SPLITS` 或 `SHADOW_ORTHOGONAL`（相机距离固定、视距短，分割收益小），`shadow_blur` 1.5–2.5 代替 PCSS；斑点影用 Decal 时注意 Mobile 的 8 个/网格限制——地面若是一整块大网格，第 9 个 NPC 的影子就会闪，桌面 Forward+ 无此限制。
- 移动端脚注：若未来移植，Mobile 渲染器下方案 A（真实剪影）仍可用但无 PCSS；方案 B 的 Decal 受 8 个限制，改用贴地四边形更稳；Compatibility 下只剩四边形斑点影与无 DoF 画面。

### 缺口
- 没找到针对“大量 Sprite3D 投影”的 Godot 4 实测帧率数据。
- `rendering/lights_and_shadows/directional_shadow/size` 等阴影贴图分辩率设置的默认值未能从 ProjectSettings 页抓到。
