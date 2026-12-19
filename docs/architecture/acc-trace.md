# 验收追溯表

由 `python tools/ci/acc_trace.py --write-doc` 生成，请勿手改。

文件引用与 covered 只表示测试映射，不表示已经运行通过或全部规则完成。

| 族 | 名称 | 展开 | 用例数 | covered | pending | not_applicable | blocked | 引用测试文件数 |
|---|---|---|---:|---:|---:|---:|---:|---:|
| ACC-M01-IDENTITY | 原件身份与资源ID | 未展开 | 0 | 0 | 0 | 0 | 0 | 9 |
| ACC-M01-IMAGE | 图像地图与组合 | 未展开 | 0 | 0 | 0 | 0 | 0 | 6 |
| ACC-M01-MUSIC | 音乐与未解释片段 | 未展开 | 0 | 0 | 0 | 0 | 0 | 4 |
| ACC-M02-ALIGNMENT | 英文参考与内容对照 | 未展开 | 0 | 0 | 0 | 0 | 0 | 0 |
| ACC-M02-GLYPH | 字形与版本校勘 | 未展开 | 0 | 0 | 0 | 0 | 0 | 1 |
| ACC-M02-TEXT | 忠实文案和控制符 | 未展开 | 0 | 0 | 0 | 0 | 0 | 27 |
| ACC-M03-LIFETIME | 持久块与身份生命周期 | 已展开 | 17 | 16 | 0 | 1 | 0 | 11 |
| ACC-M03-RNG | 随机算法与状态域 | 已展开 | 19 | 15 | 0 | 2 | 2 | 8 |
| ACC-M03-STATE | 字段表示与初态 | 已展开 | 20 | 16 | 0 | 4 | 0 | 6 |
| ACC-M04-CLOCK | 日历与游戏时间 | 已展开 | 19 | 14 | 0 | 3 | 2 | 5 |
| ACC-M04-COST | 城市行动与周期 | 已展开 | 19 | 18 | 0 | 1 | 0 | 9 |
| ACC-M04-IO | 共同I/O原协议 | 未展开 | 0 | 0 | 0 | 0 | 0 | 0 |
| ACC-M04-RETURN | 战斗/海上返回与追赶 | 已展开 | 16 | 12 | 0 | 4 | 0 | 3 |
| ACC-M05-CITY | 城市场景/门/角色 | 已展开 | 31 | 25 | 0 | 4 | 2 | 18 |
| ACC-M05-NAV | 手动/自动航行 | 已展开 | 35 | 33 | 0 | 2 | 0 | 19 |
| ACC-M05-SEAMS | 城市航海与读档接缝 | 已展开 | 20 | 19 | 0 | 0 | 1 | 13 |
| ACC-M06-BANK | 金融/王宫与国家情报 | 已展开 | 33 | 31 | 0 | 1 | 1 | 9 |
| ACC-M06-DISPATCH | 设施与补给港命令 | 已展开 | 15 | 13 | 0 | 1 | 1 | 8 |
| ACC-M06-SERVICE | 服务/赌博/命名 | 已展开 | 39 | 36 | 0 | 1 | 2 | 26 |
| ACC-M06-SHIPYARD | 船厂/订单/寄泊与罕见装备 | 已展开 | 26 | 25 | 0 | 1 | 0 | 7 |
| ACC-M06-TRADE | 贸易/物品/投资 | 已展开 | 49 | 44 | 0 | 4 | 1 | 15 |
| ACC-M07-CONDITION | 船员与健康整备 | 已展开 | 31 | 27 | 0 | 1 | 3 | 11 |
| ACC-M07-PEOPLE | 人物/名册/成长/工资 | 已展开 | 40 | 36 | 0 | 3 | 1 | 21 |
| ACC-M07-SHIPS | 船实例与槽生命周期 | 已展开 | 25 | 24 | 0 | 1 | 0 | 15 |
| ACC-M07-SUMMARY | 信息面板和装备 | 已展开 | 36 | 31 | 0 | 0 | 5 | 19 |
| ACC-M08-EXPLORE | 探索/发现/报告/宝图 | 已展开 | 42 | 37 | 0 | 3 | 2 | 26 |
| ACC-M08-NATION | 国家与港口周期 | 已展开 | 48 | 39 | 0 | 3 | 6 | 10 |
| ACC-M08-NPC | NPC目标/调度/自动战 | 已展开 | 36 | 27 | 0 | 2 | 7 | 9 |
| ACC-M08-WEATHER | 风流/疾病/海上事件 | 已展开 | 39 | 35 | 0 | 2 | 2 | 11 |
| ACC-M09-BINDING | 剧情绑定与共享槽 | 已展开 | 28 | 25 | 0 | 2 | 1 | 10 |
| ACC-M09-ROUTES | 六路线与结局静态条件 | 未展开 | 0 | 0 | 0 | 0 | 0 | 2 |
| ACC-M09-TASKS | 公共任务12模式 | 已展开 | 35 | 33 | 0 | 1 | 1 | 8 |
| ACC-M09-VM | 事件选择与解释器 | 已展开 | 59 | 53 | 0 | 1 | 5 | 23 |
| ACC-M10-COMMAND | 玩家八命令/AI/伤害 | 已展开 | 45 | 31 | 0 | 12 | 2 | 19 |
| ACC-M10-DUEL | 单挑与两类桥接 | 已展开 | 25 | 23 | 0 | 2 | 0 | 4 |
| ACC-M10-INIT | 海战初始化与部署 | 已展开 | 29 | 27 | 0 | 1 | 1 | 11 |
| ACC-M10-RESULT | 结果码与俘获战利品 | 已展开 | 41 | 40 | 0 | 1 | 0 | 18 |
| ACC-M11-APP | 启动/菜单/新游戏/退出 | 未展开 | 0 | 0 | 0 | 0 | 0 | 16 |
| ACC-M11-PARENT | 设施父层与共享上下文 | 未展开 | 0 | 0 | 0 | 0 | 0 | 1 |
| ACC-M11-PERSIST | 四种正常存取入口 | 已展开 | 22 | 21 | 0 | 0 | 1 | 9 |
| ACC-M12-F4 | 中文F4最终覆盖 | 未展开 | 0 | 0 | 0 | 0 | 0 | 1 |
| ACC-M12-LEGACY | 原存档与配置表示 | 未展开 | 0 | 0 | 0 | 0 | 0 | 0 |
| ACC-M12-RESTORE | 存读与设置衔接 | 未展开 | 0 | 0 | 0 | 0 | 0 | 3 |
| ACC-M13-AUDIO | 音乐/效果/开关/关门 | 未展开 | 0 | 0 | 0 | 0 | 0 | 16 |
| ACC-M13-HELP | 设置与帮助版本边界 | 已展开 | 9 | 7 | 0 | 0 | 2 | 10 |
| ACC-M13-INPUT | 键鼠/菜单/选择器 | 已展开 | 29 | 27 | 0 | 0 | 2 | 73 |
| ACC-M13-NAME | 中文姓名与局部取消 | 未展开 | 0 | 0 | 0 | 0 | 0 | 7 |
| ACC-M13-PRESENT | 正文/formatter/色表/图层 | 未展开 | 0 | 0 | 0 | 0 | 0 | 165 |
| ACC-X-AUDIO-GATE | 音频/设置/载档/退出 | 未展开 | 0 | 0 | 0 | 0 | 0 | 4 |
| ACC-X-CONTENT | 所有资源/文案 | 未展开 | 0 | 0 | 0 | 0 | 0 | 27 |
| ACC-X-DEVICE | 真实桌面设备 | 已展开 | 12 | 0 | 12 | 0 | 0 | 56 |
| ACC-X-F4-ZH | 中文六F4 | 未展开 | 0 | 0 | 0 | 0 | 0 | 3 |
| ACC-X-NAME-ZH | 中文姓名 | 未展开 | 0 | 0 | 0 | 0 | 0 | 5 |
| ACC-X-NATURAL-ROUTES | 六路线端到端 | 未展开 | 0 | 0 | 0 | 0 | 0 | 2 |
| ACC-X-PORTABLE | macOS/Linux方向 | 未展开 | 0 | 0 | 0 | 0 | 0 | 3 |
| ACC-X-RNG-BOUND | DOS普通随机 | 已展开 | 22 | 18 | 0 | 3 | 1 | 20 |
| ACC-X-SAVE-RECOVER | 现代存档 | 已展开 | 11 | 10 | 0 | 0 | 1 | 24 |
| ACC-X-STAGED-CANCEL | 经济/人物/战利品 | 已展开 | 29 | 25 | 0 | 4 | 0 | 40 |
| ACC-X-STORY-STATIC | 剧情/任务 | 未展开 | 0 | 0 | 0 | 0 | 0 | 12 |
| ACC-X-TIME-SEAM | 城市/航海/战斗 | 已展开 | 18 | 18 | 0 | 0 | 0 | 7 |
| ACC-X-WIDTH | 共享算术 | 已展开 | 18 | 15 | 0 | 2 | 1 | 10 |

## ACC-M01-IDENTITY

- `tests/data/test_content_packs.gd`
- `tests/data/test_game_data.gd`
- `tools/tests/test_build_content.py`
- `tools/tests/test_extensible_schema.py`
- `tools/tests/test_ls11.py`
- `tools/tests/test_manifest.py`
- `tools/tests/test_optional_port_name.py`
- `tools/tests/test_pack_policy.py`
- `tools/tests/test_packs.py`

## ACC-M01-IMAGE

- `tests/data/test_world_map.gd`
- `tests/game/test_art_resolver.gd`
- `tools/tests/test_image_output.py`
- `tools/tests/test_images.py`
- `tools/tests/test_maps.py`
- `tools/tests/test_palette_audit.py`

## ACC-M01-MUSIC

- `tests/game/test_music_native_loop.gd`
- `tests/game/test_music_player.gd`
- `tools/tests/test_music.py`
- `tools/tests/test_music_remaster.py`

## ACC-M02-ALIGNMENT

暂无文件级引用。

## ACC-M02-GLYPH

- `tools/tests/test_font.py`

## ACC-M02-TEXT

- `tests/game/test_m4c_text.gd`
- `tests/game/test_r4_facility_review.gd`
- `tests/game/test_r4_facility_view.gd`
- `tests/game/test_r5_review_projection.gd`
- `tests/game/test_r7_review1_titles.gd`
- `tests/game/test_text_unit_join.gd`
- `tests/game/test_ui_text_bindings.gd`
- `tests/unit/story/test_choice_text.gd`
- `tests/unit/test_rc104_abandon_prompts.gd`
- `tests/unit/test_rc383_rocco_name.gd`
- `tests/unit/text/test_text_pack.gd`
- `tests/unit/text/test_text_service.gd`
- `tools/tests/test_approved_names.py`
- `tools/tests/test_glyph_compat.py`
- `tools/tests/test_message_variant_bindings.py`
- `tools/tests/test_pending_line3.py`
- `tools/tests/test_story_speakers.py`
- `tools/tests/test_text_checks.py`
- `tools/tests/test_text_content.py`
- `tools/tests/test_text_export_review.py`
- `tools/tests/test_text_glossary.py`
- `tools/tests/test_text_hans_rules.py`
- `tools/tests/test_text_package_keys.py`
- `tools/tests/test_text_rebatch.py`
- `tools/tests/test_text_review.py`
- `tools/tests/test_text_supplement.py`
- `tools/tests/test_ui_review.py`

## ACC-M03-LIFETIME

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M03-LIFETIME-C01 | 舰队0C的0100位：70条模板中第1..58条置位，0008/0400/1000全零 | 2,3,6 | covered | tests/data/test_initial_state_research.gd::test_fleet_0100_template_bits_and_other_three_bits_zero |  |
| ACC-M03-LIFETIME-C02 | 视区重置保留0100清其余三位；整字4000/6000选目标与NPC重置清0100 | 1,3 | covered | tests/unit/model/test_state_lifetime.gd::test_whole_word_target_and_npc_reset_clear_0100_but_view_reset_keeps_it<br>tests/unit/test_navigation.gd::test_view_reset_preserves_only_0100_and_sets_4000 |  |
| ACC-M03-LIFETIME-C03 | 四舰队位16种组合存档往返保持原值，不按未知位清零 | 3,7 | covered | tests/unit/model/test_state_lifetime.gd::test_four_fleet_bits_survive_save_load_as_raw_values |  |
| ACC-M03-LIFETIME-C04 | 合法游标0..3投影；越界游标诊断并返回-1，不套普通域 | 1,2 | covered | tests/unit/test_navigation.gd::test_control_operations_preserve_opaque_route_bits_and_legal_cursor |  |
| ACC-M03-LIFETIME-C05 | 共享槽P/V同一存储：引用复制、数值覆盖原引用、存读保留 | 1,3,6,7 | covered | tests/unit/story/test_story_vars.gd::test_shared_slot_copy_overwrite_and_save_restore |  |
| ACC-M03-LIFETIME-C06 | 普通入口只清V63，不整体清bank | 3 | covered | tests/unit/story/test_story_vars.gd::test_enter_only_clears_63_and_chapter_clears_four_flag_bytes |  |
| ACC-M03-LIFETIME-C07 | F0先于F1；F1只清4字节旗标（32位），WORD槽保留 | 2,3 | covered | tests/flows/story/test_event_runner.gd::test_f2_stops_successor_but_applies_f0_before_f1_and_clears_flags<br>tests/unit/story/test_story_vars.gd::test_enter_only_clears_63_and_chapter_clears_four_flag_bytes |  |
| ACC-M03-LIFETIME-C08 | 绑定只捕获实体一次；后续变量变化不重绑，不可改捕获实体类别 | 3 | covered | tests/unit/story/test_story_projection.gd::test_capture_owner_and_read_byte_zero_extend<br>tests/unit/story/test_story_projection.gd::test_projection_cannot_change_captured_entity_kind |  |
| ACC-M03-LIFETIME-C09 | type18 COLONY缓冲下一次载入替换旧引用内容，读档不恢复临时区 | 3,7 | covered | tests/unit/story/test_story_projection.gd::test_colony_reload_updates_old_references_and_load_does_not_restore_scratch |  |
| ACC-M03-LIFETIME-C10 | type19名称指针单元需显式加载后才能当字符串使用 | 1,3 | covered | tests/unit/story/test_story_projection.gd::test_name_cell_requires_load_before_string_use |  |
| ACC-M03-LIFETIME-C11 | 模板→正常新游戏：保留模板日期，按十步顺序写运气、港口、发现物与视野130格 | 1,3,4 | covered | tests/flows/app/test_new_game_flow.gd::test_commit_uses_rejection_draws_and_preserves_template_date<br>tests/flows/app/test_new_game_flow.gd::test_new_game_matches_independent_numeric_reference |  |
| ACC-M03-LIFETIME-C12 | 二手船缓存3条：命中移前不消费随机，满时插前并淘汰最久未访问记录 | 3 | covered | tests/unit/model/test_state_lifetime.gd::test_used_ship_cache_moves_hit_to_front_and_evicts_oldest_on_fourth_port<br>tests/unit/test_facility_data.gd::test_stock_single_local_candidate_still_advances_three_dos_draws_and_cache_does_not |  |
| ACC-M03-LIFETIME-C13 | uid分配器递增；重复uid、过小next_uid拒绝 | 3 | covered | tests/unit/model/test_game_state.gd::test_dangling_duplicate_and_small_next_uid<br>tests/unit/model/test_game_state.gd::test_roundtrip_deep_copy_and_uid_allocator |  |
| ACC-M03-LIFETIME-C14 | FF空槽不分配身份，库存跟随逻辑槽，待交付船保留 | 2,3 | covered | tools/tests/test_state_tables.py::test_empty_reusable_slots_do_not_allocate_identity<br>tools/tests/test_state_tables.py::test_inventory_follows_logical_slot_and_pending_ship_is_retained |  |
| ACC-M03-LIFETIME-C15 | 当前玩家舰队由人物字段派生，不固定为第0舰队；读档后重新派生 | 3,7 | covered | tests/unit/model/test_state_lifetime.gd::test_player_fleet_derives_from_hero_link_not_slot_zero |  |
| ACC-M03-LIFETIME-C16 | far附属768字节区：48×16槽复用，满时左移47槽插末槽 | 3,7 | covered | tests/unit/test_voyage_log.gd::test_append_shifts_at_capacity_and_last_page<br>tests/unit/test_voyage_log.gd::test_date_code_round_trip_and_word_wrap |  |
| ACC-M03-LIFETIME-C17 | 生命周期与模拟时间、宿主计时 | 5 | not_applicable | — | 槽、旗标和缓存的生命周期由流程入口/F0/F1/读档驱动，没有时间规则；保存时日期复制归ACC-M04-CLOCK与M12。 |

## ACC-M03-RNG

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M03-RNG-C01 | 一般域LCG41C64E6D：1200次参考序列与研究8步序列逐次输出和后继一致 | 2,4 | covered | tests/unit/foundation/test_game_rng.gd::test_main_reference_sequence<br>tests/unit/foundation/test_rng_contract.gd::test_research_sequences_for_both_lcg_families |  |
| ACC-M03-RNG-C02 | 剧情域LCG5D588B65：取bits8..22，参考序列与研究序列一致 | 2,4 | covered | tests/unit/foundation/test_game_rng.gd::test_story_reference_sequence<br>tests/unit/foundation/test_rng_contract.gd::test_research_sequences_for_both_lcg_families |  |
| ACC-M03-RNG-C03 | 上界0返回0不推进，上界1推进一次返回0，65536按u16为0 | 2,4 | covered | tests/unit/foundation/test_game_rng.gd::test_zero_one_and_u16_bounds<br>tests/unit/foundation/test_rng_contract.gd::test_research_sequences_for_both_lcg_families |  |
| ACC-M03-RNG-C04 | 上界>32767结果仍为0..32767；负AX位型按u16（-1即65535） | 2,4 | covered | tests/unit/foundation/test_rng_contract.gd::test_large_and_negative_bounds_use_u16_and_fifteen_bit_sample |  |
| ACC-M03-RNG-C05 | main/story/ext各自状态独立，一个域调用不推进其他域 | 4 | covered | tests/unit/foundation/test_game_rng.gd::test_sources_are_independent_and_percent_always_draws<br>tests/unit/foundation/test_rng_contract.gd::test_ext_follows_main_algorithm_with_independent_state_and_trace_source |  |
| ACC-M03-RNG-C06 | 百分比判定0与100也各消费一次R100 | 1,2,4 | covered | tests/unit/foundation/test_game_rng.gd::test_sources_are_independent_and_percent_always_draws |  |
| ACC-M03-RNG-C07 | ED保存u16(state>>8)不推进，EC恢复s16<<8；8条研究往返向量 | 2,3,4 | covered | tests/flows/story/test_event_runner.gd::test_ec_ed_signed_seed_write_and_unsigned_word_read_without_roll<br>tests/unit/foundation/test_rng_contract.gd::test_ed_saves_u16_fragment_and_ec_restores_sign_extended_without_roll |  |
| ACC-M03-RNG-C08 | 剧情EB用剧情域：上界0写0且不推进，上界1/2各推进一次，一般域不变 | 1,2,4 | covered | tests/flows/story/test_event_runner.gd::test_native_exit_rng_zero_unknown_continues_and_f8<br>tests/unit/foundation/test_rng_contract.gd::test_story_eb_uses_story_domain_zero_writes_zero_without_advance |  |
| ACC-M03-RNG-C09 | 剧情派发播种（主角/共享两公式） | 3,4 | blocked | — | core/flows/story/story_service.gd::_seed 标 TODO(needs-research)：DOS 38680/387D6 播种与 Windows 43F830 未证等价，DS0532..0535 与 hero+24/+26 的DOS字段绑定未核；在绑定确认前不能宣称按DOS公式实现。 |
| ACC-M03-RNG-C10 | 初值：一般域BSS清零为0，剧情域文件初值1；会话与真实模板一致 | 2,3 | covered | tests/data/test_initial_state_research.gd::test_template_rng_domains_start_from_research_initial_values<br>tests/unit/foundation/test_rng_contract.gd::test_session_starts_main_zero_story_one_and_keeps_ext_persistent |  |
| ACC-M03-RNG-C11 | 存档保存并恢复三域种子，读档后序列与不读档逐次一致 | 7 | covered | tests/unit/foundation/test_rng_contract.gd::test_saved_seeds_continue_identically_after_load |  |
| ACC-M03-RNG-C12 | 新游戏初始化：R101运气、98条发现物50/10成功的拒绝抽样次数不固定 | 1,3,4 | covered | tests/flows/app/test_new_game_flow.gd::test_commit_uses_rejection_draws_and_preserves_template_date<br>tests/flows/app/test_new_game_flow.gd::test_new_game_matches_independent_numeric_reference |  |
| ACC-M03-RNG-C13 | 追踪记录来源、标签、前后状态和值；关闭追踪不改变消费；种子u32回绕 | 3,4 | covered | tests/unit/foundation/test_game_rng.gd::test_seed_wrap_and_story_trace<br>tests/unit/foundation/test_game_rng.gd::test_wait_and_trace_switch |  |
| ACC-M03-RNG-C14 | 扩展域ext沿用main算法、独立状态；旧档缺ext时派生并在推进后持久 | 3,6,7 | covered | tests/unit/foundation/test_rng_contract.gd::test_ext_follows_main_algorithm_with_independent_state_and_trace_source |  |
| ACC-M03-RNG-C15 | DOS版本差异：R1推进（Windows一般随机R1不推进），二手船单候选仍消费 | 6 | covered | tests/unit/foundation/test_game_rng.gd::test_zero_one_and_u16_bounds<br>tests/unit/test_facility_data.gd::test_stock_single_local_candidate_still_advances_three_dos_draws_and_cache_does_not |  |
| ACC-M03-RNG-C16 | OPEN库域与FMDRV音频噪声域 | 4,6 | not_applicable | — | core-contracts §2规定只影响画面和音效的域在表现层用引擎随机，不进规则层；OPEN的外部消费者研究未证。 |
| ACC-M03-RNG-C17 | 142个计算型随机调用候选与业务的关联 | 4 | blocked | — | 研究明确142候选的随机关联未证，没有可用合同；按需在具体业务调用点追回调生产者。 |
| ACC-M03-RNG-C18 | 随机与模拟时间、宿主计时 | 5 | not_applicable | — | 算法无时间输入，工厂只接收持久化种子；宿主轮询换算是否改变等待次数归ACC-X-RNG-BOUND-C19。 |
| ACC-M03-RNG-C19 | 选择界面外层轮询每单位丢弃一次R100，等价于n次roll(100) | 4 | covered | tests/flows/app/test_interaction.gd::test_two_menus_number_and_cancel<br>tests/unit/foundation/test_game_rng.gd::test_wait_and_trace_switch |  |

## ACC-M03-STATE

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M03-STATE-C01 | 有符号字段按小端s16导入：经验-32768/32767、水量负值保留符号 | 2,6 | covered | tools/tests/test_state_tables.py::test_person_signed_experience_reserved_fleet_and_unused_skill_bits<br>tools/tests/test_state_tables.py::test_ship_inventory_captain_delivery_union |  |
| ACC-M03-STATE-C02 | 等级字段整BYTE保留0..255，不按能力上限100收窄 | 2 | covered | tools/tests/test_state_tables.py::test_person_levels_preserve_entire_byte_under_6210342008 |  |
| ACC-M03-STATE-C03 | 未赋名位（发现物08、物品20/40/80、港口NPC02/04/80）全256字节值导入并往返保留 | 2,3,7 | covered | tests/unit/model/test_game_state.gd::test_story_preserved_unknown_conditions_roundtrip<br>tools/tests/test_state_tables.py::test_research_unknown_bits_survive_initial_import |  |
| ACC-M03-STATE-C04 | 联合字段：库存+1B船长/交付港共用字节，空货物ID映射-1 | 1,3 | covered | tests/unit/model/test_game_state.gd::test_identity_capacity_fixed_counts_and_inventory_union<br>tools/tests/test_state_tables.py::test_ship_inventory_captain_delivery_union |  |
| ACC-M03-STATE-C05 | 原单位保留：船型船员十人单位、价格原单位、容量原值 | 2,6 | covered | tools/tests/test_state_tables.py::test_ship_type_keeps_original_units |  |
| ACC-M03-STATE-C06 | 哨兵：FF空槽不建实体，人物舰队FE保留为reserved_fe，调查FF整字节哨兵 | 2,3 | covered | tools/tests/test_state_tables.py::test_empty_reusable_slots_do_not_allocate_identity<br>tools/tests/test_state_tables.py::test_person_signed_experience_reserved_fleet_and_unused_skill_bits<br>tools/tests/test_state_tables.py::test_pub_investigation_ff_is_whole_byte_sentinel |  |
| ACC-M03-STATE-C07 | 悬空原索引按原值保留并发诊断，往返不丢失 | 1,3,7 | covered | tests/unit/model/test_game_state.gd::test_preserved_dangling_records_roundtrip_with_diagnostic<br>tools/tests/test_state_tables.py::test_dangling_indices_are_preserved_and_reported |  |
| ACC-M03-STATE-C08 | 反序列化拒绝缺字段、错类型、越界、重复uid和过小next_uid，失败不产生部分状态 | 1,2 | covered | tests/unit/model/test_game_state.gd::test_dangling_duplicate_and_small_next_uid<br>tests/unit/model/test_game_state.gd::test_missing_wrong_type_and_out_of_range<br>tools/tests/test_state_tables.py::test_person_schema_rejects_corruption |  |
| ACC-M03-STATE-C09 | JSON数值身份：8与8.0同值，拒绝8.5、字符串、布尔及嵌套数值重复 | 2,7 | covered | tests/unit/story/test_json_numeric_identity.gd::test_integer_enum_keeps_numeric_identity_after_json_load<br>tests/unit/story/test_json_numeric_identity.gd::test_unique_items_rejects_numeric_duplicates_in_nested_json |  |
| ACC-M03-STATE-C10 | 国家原低四位0..15、未知关系位与事件港7原字节往返 | 2,3,7 | covered | tests/unit/model/test_game_state.gd::test_nation_raw_nibble_and_unknown_relation_bits_roundtrip<br>tools/tests/test_state_tables.py::test_nation_event_ports_preserve_all_seven_raw_bytes |  |
| ACC-M03-STATE-C11 | 静态与动态字段各有唯一拥有者，静态表不含运行时字段 | 6 | covered | tools/tests/test_state_tables.py::test_static_dynamic_fields_have_one_owner<br>tools/tests/test_state_tables.py::test_static_tables_exclude_runtime_fields |  |
| ACC-M03-STATE-C12 | Schema本身有效，32117字节合成模板通过并具原版固定数量（120人/70舰队） | 2,6 | covered | tests/unit/model/test_game_state.gd::test_identity_capacity_fixed_counts_and_inventory_union<br>tools/tests/test_state_tables.py::test_schemas_are_valid_and_full_synthetic_template_validates |  |
| ACC-M03-STATE-C13 | 真实模板首/中/末记录（人物0/60/119、舰队0/35/69）与研究原字节一致，FE人物10条 | 6 | covered | tests/data/test_initial_state_research.gd::test_template_calendar_starts_1522_may_17<br>tests/data/test_initial_state_research.gd::test_template_first_middle_last_records_match_research_bytes |  |
| ACC-M03-STATE-C14 | 世界事件XY交错步长，不当作连续X数组 | 6 | covered | tools/tests/test_state_tables.py::test_world_event_coordinate_stride |  |
| ACC-M03-STATE-C15 | 源指纹跟随字段契约变化，忽略检出换行差异 | 6 | covered | tools/tests/test_state_tables.py::test_source_fingerprint_ignores_checkout_newlines_but_tracks_contract |  |
| ACC-M03-STATE-C16 | 完整状态往返相等且深拷贝互不影响 | 3,7 | covered | tests/unit/model/test_game_state.gd::test_roundtrip_deep_copy_and_uid_allocator |  |
| ACC-M03-STATE-C17 | 前缀8字节、五类尾部、技能高三位与CB0/1005废位不建模 | 3,7 | not_applicable | — | research-gap-closure结论总表：前缀CA7、1004低字节、100A–100D、1045、10A7为“未使用的保留字节”；五类尾部“全程序无读写，只在整块复制或存档时搬运”；persons+0x30的20/40/80、CB0的04/08/10/20、1005的01/02/04为废位。第137行实施说明1：不需要业务逻辑，新存档不必保存，首版不导入旧档。 |
| ACC-M03-STATE-C18 | 字段表示不调用随机 | 4 | not_applicable | — | 字段宽度、符号、导入与校验本身没有随机调用；初态随机写入由ACC-M03-RNG-C12与ACC-M03-LIFETIME-C11覆盖。 |
| ACC-M03-STATE-C19 | 字段表示与模拟时间、宿主计时无关 | 5 | not_applicable | — | time_semantics规定时间由MOD04拥有；本族只验证表示，日期推进归ACC-M04-CLOCK。 |
| ACC-M03-STATE-C20 | 英文/Windows记录布局不套用到中文版 | 6 | not_applicable | — | 内容只从DOS中文版导入（state_tables只实现中文布局），不存在第二种运行时布局可比较；版本差异的随机部分见ACC-M03-RNG-C15。 |

## ACC-M04-CLOCK

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M04-CLOCK-C01 | 年末年份递增与52退休门，非年末不重复年结 | 1,2,3,5 | covered | tests/flows/test_time.gd::test_year_51_to_52_continues_and_month_boundary_skips_yearly |  |
| ACC-M04-CLOCK-C02 | 退休前人物及酒馆BYTE递增的顺序 | 1,3,5 | covered | tests/flows/fleet/test_persons_yearly.gd::test_retirement_ages_people_and_pub_before_game_over |  |
| ACC-M04-CLOCK-C03 | 年结与宿主计时器独立，人物处理不取随机 | 4,5 | covered | tests/flows/test_sea_time.gd::test_host_wall_clock_delays_do_not_change_game_ticks_catchup_or_random<br>tests/flows/test_time.gd::test_year_end_wraps_both_byte_ages_before_retirement_and_never_reapplies |  |
| ACC-M04-CLOCK-C04 | 合法边界存档读回后不重复年结 | 5,7 | covered | tests/flows/test_time.gd::test_year_end_saved_at_boundary_loads_and_continues_without_second_yearly |  |
| ACC-M04-CLOCK-C05 | 日期与年结消息外键、中文地址与英文差异分别绑定 | 6 | blocked | — | EndingFlow 已实现退休 1016 消息、保存机会与生涯演出；tests/flows/app/test_ending_flow.gd::test_retirement_message_keeps_original_year_end_date_and_offers_save 覆盖中文退休日期顺序。尚缺本编号要求的年结消息外键与中英版本差异的完整独立断言映射，日期投影或单一中文消息测试不能替代，保留 blocked。 |
| ACC-M04-CLOCK-C06 | 年结之外的tick/月/日历成本等价类仍待逐表展开 | 1,2,3,4,5,6,7 | not_applicable | — | 本号为“年结之外全部等价类待展开”的占位，已按合同逐项拆分为C08..C19，不再承载独立断言。 |
| ACC-M04-CLOCK-C07 | year_offset52→53退休时人物及酒馆255→0、GAME_OVER(0x10)、三随机域不变 | 1,2,3,4,5 | covered | tests/flows/fleet/test_persons_yearly.gd::test_retirement_ages_people_and_pub_before_game_over |  |
| ACC-M04-CLOCK-C08 | 53年×12月共636项日历表；保留原闰年判断（仅偏移0二月29日） | 2,6 | covered | tests/unit/test_calendar_rules.gd::test_research_calendar_all_636_months |  |
| ACC-M04-CLOCK-C09 | add_ticks跨日/月/年返回有序边界；负成本与非法日历拒绝且不写状态 | 1,2,3 | covered | tests/flows/test_time.gd::test_multiple_days_and_invalid_advance_do_not_mutate<br>tests/unit/test_calendar_rules.gd::test_boundaries_and_costs_preserve_original_clock |  |
| ACC-M04-CLOCK-C10 | 日结WORLD-MIDNIGHT、月结MONTH-WORLD/NATION/REBUILD/PERSONNEL、年结YEAR的固定顺序；未接步骤跳过且不取随机 | 1,3,4 | covered | tests/flows/test_time.gd::test_year_seam_runs_ordered_steps_and_wraps_age |  |
| ACC-M04-CLOCK-C11 | 一日72tick、每tick20分钟；显示年1501+偏移、月日一基 | 2,6 | covered | tests/flows/test_time.gd::test_game_date_projects_1501_base_and_twenty_minute_ticks |  |
| ACC-M04-CLOCK-C12 | 就寝推进到72，日结后起点24（08:00），共享日BYTE递增，未接诊断只一次 | 1,2,3 | covered | tests/flows/test_time.gd::test_rest_crosses_once_starts_eight_and_diagnostics_only_once |  |
| ACC-M04-CLOCK-C13 | 日内追赶b→运行tick、日后0→新起点，仅b<70调用且两段不去重；每舰请求数公式三组(s,e,n) | 1,2,4,5 | covered | tests/flows/test_sea_time.gd::test_daily_request_count_follows_saved_start_end_and_next_start_formula<br>tests/flows/test_sea_time.gd::test_rest_post_midnight_catchup_skips_70_71_and_runs_despite_terminal_daily_result |  |
| ACC-M04-CLOCK-C14 | 环境门：保存起点非0时每轮调用，起点0仅tick%12==0 | 1,2,5 | covered | tests/flows/test_sea_time.gd::test_fresh_loaded_state_restores_date_without_replaying_old_work<br>tests/flows/test_world_weather.gd::test_port_action_gate_redraws_wind_on_twelve_tick_boundary |  |
| ACC-M04-CLOCK-C15 | F0加载：恢复保存日期，不追赶、不追加时间，旧上下文关闭；恢复先于G | 1,3,5,7 | covered | tests/flows/test_sea_time.gd::test_callback_adopting_loaded_state_aborts_old_stack_without_advancing_new_state<br>tests/flows/test_sea_time.gd::test_termination_catches_up_before_gate_but_load_does_not |  |
| ACC-M04-CLOCK-C16 | 周期回调返回G/F0立即停止后续步骤，已发生写回保留，旧服务关闭不再提交 | 1,3 | covered | tests/flows/test_sea_time.gd::test_rest_post_midnight_catchup_skips_70_71_and_runs_despite_terminal_daily_result<br>tests/flows/test_time.gd::test_retirement_still_increments_pub_and_interrupt_stops_following_steps |  |
| ACC-M04-CLOCK-C17 | 运行四BYTE(734..737)与保存继续点(E2E..E31)双副本及save.clock-copy/continue.setup复制 | 3,7 | not_applicable | — | 总体架构规定不复制原版内存布局：Calendar为单一状态，保存起点由DaySchedule.restore承担；可观测的保存/读档/起点行为由C04、C14、C15覆盖。 |
| ACC-M04-CLOCK-C18 | MOD04-U01脚本/间接写者日期别名（V18经16位回绕命中日期的坏档反例） | 3,6 | not_applicable | — | 现代剧情变量与Calendar是独立对象，没有共享存储，原版DS别名不可复现；正常域无脚本日期/休息写入是研究结论，不需在实现层另造写入口。 |
| ACC-M04-CLOCK-C19 | 任意周期回调CANCELLED后的持久可重入点 | 1,7 | blocked | — | 研究未发布任意可取消周期回调的可重入点合同（NR-M3B-TIME-01）；当前保守关闭旧服务、保留已写入副作用，不能把半结算状态继续或存档。 |

## ACC-M04-COST

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M04-COST-C01 | 年结人物年龄与酒馆年龄BYTE各自回绕且无新增时间 | 2,3,5 | covered | tests/flows/test_time.gd::test_year_end_wraps_both_byte_ages_before_retirement_and_never_reapplies |  |
| ACC-M04-COST-C02 | 人物/酒馆处理在退休门前，无随机无事件 | 1,3,4,5 | covered | tests/flows/test_time.gd::test_year_end_wraps_both_byte_ages_before_retirement_and_never_reapplies |  |
| ACC-M04-COST-C03 | 取消不回退此前年结；重入不重复提交 | 1,3 | covered | tests/flows/test_sea_time.gd::test_rest_post_midnight_catchup_skips_70_71_and_runs_despite_terminal_daily_result<br>tests/flows/test_time.gd::test_year_end_wraps_both_byte_ages_before_retirement_and_never_reapplies |  |
| ACC-M04-COST-C04 | 年结完成允许边界存档后继续 | 7 | covered | tests/flows/test_time.gd::test_year_end_saved_at_boundary_loads_and_continues_without_second_yearly |  |
| ACC-M04-COST-C05 | 中文1B326人物+2Ah与酒馆+0Dh，不套英文偏移 | 6 | covered | tools/tests/test_yearly_age_offsets.py::test_chinese_age_offsets_are_bound_and_english_offsets_are_not_reused |  |
| ACC-M04-COST-C06 | 其他休息/设施/脚本成本及取消分支待后续完整展开 | 1,2,3,4,5,6,7 | not_applicable | — | 本号为“其他休息/设施/脚本成本待展开”占位，已按action-time.json逐项拆分为C08..C19，不再承载独立断言。 |
| ACC-M04-COST-C07 | 单独人物年结只改年龄，不改日历和任意随机域；只有既有调度事件 | 3,4,5 | covered | tests/flows/fleet/test_persons_yearly.gd::test_yearly_callback_changes_only_ages_without_events |  |
| ACC-M04-COST-C08 | 12类建筑开放统一R3+2（2..4tick），入口只抽一次且先于剧情/默认设施 | 1,2,4 | covered | tests/flows/test_building_visit.gd::test_twelve_open_buildings_draw_once_before_hooks_and_cancel_keeps_cost<br>tests/unit/test_calendar_rules.gd::test_boundaries_and_costs_preserve_original_clock |  |
| ACC-M04-COST-C09 | 关闭/无入口成本0：不抽随机、不下移、不执行事件与服务，显示关闭文案 | 1,3,4,6 | covered | tests/flows/test_building_visit.gd::test_closed_buildings_cost_zero_without_draw_move_or_hook |  |
| ACC-M04-COST-C10 | 中文旅馆selector2就寝：设置就寝位后父层推进至72，日结后起点24 | 1,2,3,6 | covered | tests/flows/test_building_visit.gd::test_lodge_submenus_share_one_entry_cost_and_check_in_sleeps_to_eight<br>tests/flows/test_time.gd::test_rest_crosses_once_starts_eight_and_diagnostics_only_once |  |
| ACC-M04-COST-C11 | 港口设施出航与拒绝出航都保留同一入口成本 | 1,3 | covered | tests/flows/test_building_visit.gd::test_harbor_sail_consumes_entry_cost_before_leaving_and_decline_keeps_it |  |
| ACC-M04-COST-C12 | 设施内子菜单反复进出共用一次入口成本（Gossip/Info循环，就寝退出） | 1,4 | covered | tests/flows/test_building_visit.gd::test_lodge_submenus_share_one_entry_cost_and_check_in_sleeps_to_eight |  |
| ACC-M04-COST-C13 | 回调取消/失败不退款：成本在返回父层后加到运行tick | 1,3,5 | covered | tests/flows/test_building_visit.gd::test_twelve_open_buildings_draw_once_before_hooks_and_cancel_keeps_cost |  |
| ACC-M04-COST-C14 | 出港：城市父层先消费港口成本再交付海上，随后海上一步+1 | 1,3,5 | covered | tests/flows/test_building_visit.gd::test_harbor_sail_consumes_entry_cost_before_leaving_and_decline_keeps_it<br>tests/flows/test_city_flow.gd::test_harbor_is_building_preserves_return_position_and_hook_once<br>tests/flows/test_voyage.gd::test_departure_preserves_position_and_city_cost_then_stopped_step_costs_one |  |
| ACC-M04-COST-C15 | 海上一步成本1tick；菜单本身与忽略输入不推进，取消输入仍完成父层一步 | 1,5 | covered | tests/flows/test_sea_menu.gd::test_six_chinese_commands_live_gates_and_anchor_toggle<br>tests/flows/test_voyage.gd::test_ignored_menu_costs_zero_and_cancelled_sea_input_still_consumes_tick |  |
| ACC-M04-COST-C16 | 城市行走、碰撞、闲置不按步消耗游戏时间 | 1,5 | covered | tests/flows/test_city_flow.gd::test_walking_costs_no_time_and_walk_session_is_not_saved |  |
| ACC-M04-COST-C17 | 海战直接时间写者：完整10×4序位才+1，与SEA_STEP分开计 | 1,2,5 | covered | tests/flows/test_sea_time.gd::test_forty_completed_sequences_and_parent_tick_are_separate<br>tests/flows/test_sea_time.gd::test_night_entry_and_incomplete_round_do_not_add_battle_time |  |
| ACC-M04-COST-C18 | F0加载：已抽成本不回滚随机但不加到日历，抑制就寝和后续日处理 | 1,3,4,7 | covered | tests/flows/test_building_visit.gd::test_load_from_hook_unwinds_before_cost_is_added_but_keeps_draw |  |
| ACC-M04-COST-C19 | 补给港100..129沿用Harbor入口成本，仅出航/补给/改名三项、无就寝 | 1,2,6 | covered | tests/flows/test_building_visit.gd::test_supply_port_harbor_uses_same_entry_cost_and_has_no_sleep_command |  |

## ACC-M04-IO

暂无文件级引用。

## ACC-M04-RETURN

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M04-RETURN-C01 | BATTLE-NORMAL：40个序位全部完成才tick+1；时间接口不取随机 | 1,2,3,4 | covered | tests/flows/test_sea_time.gd::test_forty_completed_sequences_and_parent_tick_are_separate |  |
| ACC-M04-RETURN-C02 | BATTLE-EARLY：未完成回合提前返回不加tick，下次遭遇从序位0开始 | 1,2,3 | covered | tests/flows/test_sea_time.gd::test_night_entry_and_incomplete_round_do_not_add_battle_time<br>tests/flows/test_voyage.gd::test_partial_battle_return_resets_sequence_for_next_encounter_after_parent_step |  |
| ACC-M04-RETURN-C03 | BATTLE-NIGHT：入口tick≥63不打新回合；62完成一回合到63即夜幕 | 1,2,5 | covered | tests/flows/test_sea_time.gd::test_night_entry_and_incomplete_round_do_not_add_battle_time<br>tests/flows/test_voyage.gd::test_tick_62_encounter_completes_one_round_before_night_and_skips_parent_inc |  |
| ACC-M04-RETURN-C04 | 战斗正常返回后海上父层仍处理玩家并另行tick+1 | 1,5 | covered | tests/flows/test_sea_time.gd::test_forty_completed_sequences_and_parent_tick_are_separate<br>tests/flows/test_voyage.gd::test_partial_battle_return_resets_sequence_for_next_encounter_after_parent_step |  |
| ACC-M04-RETURN-C05 | G终止：跳过父层玩家步进与INC，但日内战略追赶在G检查之前 | 1,3,5 | covered | tests/flows/test_sea_time.gd::test_termination_catches_up_before_gate_but_load_does_not<br>tests/flows/test_voyage.gd::test_nonzero_g_skips_player_movement_and_parent_tick<br>tests/flows/test_voyage.gd::test_tick_62_encounter_completes_one_round_before_night_and_skips_parent_inc |  |
| ACC-M04-RETURN-C06 | F0加载：比G更早退出，不追赶、不推进，旧上下文不能写新状态 | 1,3,5,7 | covered | tests/flows/test_sea_time.gd::test_termination_catches_up_before_gate_but_load_does_not<br>tests/flows/test_voyage.gd::test_loading_during_input_exits_before_old_movement_and_parent_tick<br>tests/flows/test_voyage.gd::test_world_callback_adoption_returns_load_and_closes_old_calendar |  |
| ACC-M04-RETURN-C07 | MENU-CANCEL：菜单取消无直接时间，父层仍NPC→玩家→tick+1 | 1,5 | covered | tests/flows/test_voyage.gd::test_ignored_menu_costs_zero_and_cancelled_sea_input_still_consumes_tick<br>tests/flows/test_voyage.gd::test_menu_cancel_still_runs_one_parent_tick_and_port_menu_enters_after_npc |  |
| ACC-M04-RETURN-C08 | MENU-END：中文Options回标题以G88返回，不移动玩家、不tick | 1,3,5 | covered | tests/flows/test_sea_menu.gd::test_options_return_to_title_ends_voyage_before_player_step_and_tick |  |
| ACC-M04-RETURN-C09 | MENU-LOAD：菜单读档返回F0，跳过本步tick | 1,5,7 | covered | tests/flows/test_sea_menu.gd::test_items_cancel_reopens_menu_then_options_load_skips_tick |  |
| ACC-M04-RETURN-C10 | MENU-VIEW/GOSSIP/BATTLE（英文DOS菜单项4..6及主动战斗tick15..59门） | 1,6 | not_applicable | — | 中文版海上菜单只有6项（MOD05:DOS-CH:SEA-COMMAND:00..05），没有查看/交涉/主动战斗入口；英文选择表不能套用到中文同索引。 |
| ACC-M04-RETURN-C11 | 非法序位（跳号、-1、40）诊断并从序位0重新开始，不推进tick | 1,2 | covered | tests/flows/test_sea_time.gd::test_out_of_order_or_out_of_range_battle_sequence_is_rejected_and_restarts |  |
| ACC-M04-RETURN-C12 | 战斗内部公式、战术命令8项与A075初始化跳过战术循环 | 1,4 | not_applicable | — | 属MOD10战斗内部（ACC-M10-COMMAND等族），时间族只验收序位/夜幕/返回接口；tests/unit/combat/test_battle_rounds.gd 另由战斗族映射。 |
| ACC-M04-RETURN-C13 | 宿主墙钟延迟不改变战斗tick、父层INC和追赶顺序 | 5 | covered | tests/flows/test_sea_time.gd::test_host_wall_clock_delays_do_not_change_game_ticks_catchup_or_random |  |
| ACC-M04-RETURN-C14 | 资源/文案外键与版本差异 | 6 | not_applicable | — | 战斗返回时间接口不引用资源或文案；唯一版本差异是菜单项数，已单列C10。 |
| ACC-M04-RETURN-C15 | 战斗返回矩阵中的随机调用 | 4 | not_applicable | — | 返回矩阵的时间接口本身零随机，已在C01/C11以随机种子不变断言；战斗内部随机属MOD10。 |
| ACC-M04-RETURN-C16 | 未完成回合后在海上步边界存档，读档后新服务从序位0计完整回合 | 7 | covered | tests/flows/test_sea_time.gd::test_partial_battle_saved_at_sea_step_loads_with_fresh_round_sequence |  |

## ACC-M05-CITY

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M05-CITY-C01 | 港0..99各自选图与图块组，100..129用map100+tileset3，130拒绝 | 1,2,6 | covered | tests/unit/test_city.gd::test_all_research_maps_and_doors_use_explicit_definitions<br>tools/tests/test_maps.py::test_city_selection_and_threshold_boundaries |  |
| ACC-M05-CITY-C02 | 扩展港显式map/tileset，不按ID区间推断 | 2,6 | covered | tests/unit/test_city.gd::test_all_research_maps_and_doors_use_explicit_definitions |  |
| ACC-M05-CITY-C03 | 两脚碰撞：左格<meta[2]，右格<meta[3]且(<meta[1]或≥meta[2])；meta[0]不读；出界阻挡 | 1,2 | covered | tests/unit/test_city_walk.gd::test_two_foot_thresholds_and_first_door<br>tools/tests/test_maps.py::test_city_selection_and_threshold_boundaries |  |
| ACC-M05-CITY-C04 | 图块/头字段/门坏值逐项校验，不被批量校验放过 | 1,2 | covered | tests/data/test_city_validation.gd::test_non_tile_constraints_and_input_ownership_are_preserved<br>tests/data/test_city_validation.gd::test_tile_validation_matches_schema_for_boundaries_and_malformed_values |  |
| ACC-M05-CITY-C05 | 1560个门实例逐项解析到建筑 | 1,6 | covered | tests/unit/test_city.gd::test_all_research_maps_and_doors_use_explicit_definitions |  |
| ACC-M05-CITY-C06 | 门坐标精确首匹配；FF坐标原样保留，不当作出口 | 1,2 | covered | tests/unit/test_city_walk.gd::test_two_foot_thresholds_and_first_door |  |
| ACC-M05-CITY-C07 | 进港：Harbor门下一行入口、相机0..72钳制；缺入口拒绝 | 1,2,3 | covered | tests/unit/test_city_walk.gd::test_actors_stop_before_terrain_and_invalid_entry_rejected<br>tests/unit/test_city_walk.gd::test_entry_walk_scroll_slide_tie_and_phase |  |
| ACC-M05-CITY-C08 | 走一步与滚屏阈值4/18、相机0..72 | 2,3 | covered | tests/unit/test_city_walk.gd::test_entry_walk_scroll_slide_tie_and_phase |  |
| ACC-M05-CITY-C09 | 旁路搜索：最多19格、平手选第二侧、只移一格，方向取实际位移 | 1,2,3 | covered | tests/unit/test_city_walk.gd::test_entry_walk_scroll_slide_tie_and_phase<br>tests/unit/test_city_walk.gd::test_slide_direction_uses_actual_displacement |  |
| ACC-M05-CITY-C10 | 主角相位先XOR 280h再选帧，帧只翻转一次 | 3 | covered | tests/unit/test_city_walk.gd::test_entry_walk_scroll_slide_tie_and_phase |  |
| ACC-M05-CITY-C11 | 130港1040个初始人物位置全量 | 1,6 | covered | tests/unit/test_city_actors.gd::test_all_published_city_actor_initial_positions<br>tests/unit/test_city_door_walkthrough.gd::test_hero_enters_door_cell_occupied_by_pedestrian<br>tests/unit/test_city_door_walkthrough.gd::test_non_door_cell_still_collides_with_pedestrian |  |
| ACC-M05-CITY-C12 | 特殊人物四个门条件与港口精确偏移 | 1,2 | covered | tests/unit/test_city_actors.gd::test_special_actor_four_gates_and_exact_harbor_offsets |  |
| ACC-M05-CITY-C13 | 人物随机更新：夜间重置不抽、固定人物仅视区内抽、顺序占位与朝向帧 | 1,4,5 | covered | tests/unit/test_city_actors.gd::test_actor_sequential_occupancy_rejection_direction_and_frame<br>tests/unit/test_city_actors.gd::test_night_reinitializes_without_draws_fixed_only_draws_in_view<br>tests/unit/test_city_door_walkthrough.gd::test_actor_update_draws_unchanged_after_walking_through |  |
| ACC-M05-CITY-C14 | 提示门：计数≥10提示先于地形且不移动；<10人物挡路进入旁路；侧前方越界放弃 | 1,2,3 | covered | tests/unit/test_city_actors.gd::test_actor_blocks_only_east_side_so_hero_slides_west<br>tests/unit/test_city_actors.gd::test_ahead_actor_continues_search_but_ahead_outside_city_abandons_side<br>tests/unit/test_city_actors.gd::test_prompt_counter_ten_exits_before_terrain_nine_advances_without_prompt |  |
| ACC-M05-CITY-C15 | 入港日期门：月/日/tick任一BYTE≥240中断，年份不参与 | 1,2 | covered | tests/flows/test_city_flow.gd::test_entry_date_gate_rejects_byte_240_fields_but_ignores_year |  |
| ACC-M05-CITY-C16 | 提示selector映射原MESSAGE稳定ID及港口/日期/船只/人物条件 | 1,6 | covered | tests/flows/test_city_prompts.gd::test_all_prompt_ids_match_original_index<br>tests/flows/test_city_prompts.gd::test_basic_selector_ports_dates_and_two_message_order<br>tests/flows/test_city_prompts.gd::test_port_description_gates_and_current_person_nation<br>tests/flows/test_city_prompts.gd::test_ship_stock_uses_instance_slot_not_type_and_empty_is_641 |  |
| ACC-M05-CITY-C17 | 开放建筑先抽R3+2再下移一格；关闭零成本、不动、不抽 | 1,3,4 | covered | tests/flows/test_building_visit.gd::test_closed_buildings_cost_zero_without_draw_move_or_hook<br>tests/flows/test_building_visit.gd::test_twelve_open_buildings_draw_once_before_hooks_and_cancel_keeps_cost<br>tests/flows/test_city_flow.gd::test_harbor_is_building_preserves_return_position_and_hook_once |  |
| ACC-M05-CITY-C18 | 进港剧情只在会话初始化调用一次；同港设施返回保留会话；门3是设施不直接出海 | 1,3 | covered | tests/flows/test_city_flow.gd::test_harbor_is_building_preserves_return_position_and_hook_once<br>tests/flows/test_city_flow.gd::test_real_story_port_hook_runs_before_first_city_input_only_once |  |
| ACC-M05-CITY-C19 | 进港剧情读档中断不进入行走；未接日历时离港跳过时间 | 1,7 | covered | tests/flows/test_city_flow.gd::test_entry_interrupt_and_null_calendar_skip |  |
| ACC-M05-CITY-C20 | 城市地图载荷返回副本，SHA篡改拒绝装载 | 3,6 | covered | tests/flows/test_city_flow.gd::test_map_payload_copy_and_hash_rejection |  |
| ACC-M05-CITY-C21 | 提示退出与输入期读档：不移动、不做人物随机更新 | 1,4,7 | covered | tests/flows/test_city_prompts.gd::test_hint_exit_does_not_move_or_update_random<br>tests/flows/test_city_prompts.gd::test_load_during_input_interrupts_without_random_or_actor_update |  |
| ACC-M05-CITY-C22 | 四分块128字节图像+32字节遮罩AND/OR合成与reverse4平面取色 | 6 | not_applicable | — | 画面表现不在M3范围；K06设计（docs/architecture/modules/city.md §8）规定新实现用透明PNG精灵，不照搬原版合成，只保留帧选择规则（C10）。 |
| ACC-M05-CITY-C23 | 5张原色表与144个时刻/选项选择 | 5,6 | not_applicable | — | 色表属K15表现层，不在M3规则范围；core仅提供只读get_palette_selection，不推进日程，其画面验收归ACC-M13族。 |
| ACC-M05-CITY-C24 | 88个姿态参数组合→72个角色帧/288个四分块的资源映射 | 6 | not_applicable | — | 角色帧资源映射属表现层（K15），M3只覆盖人物位置/朝向/帧序号规则（C11..C14）。 |
| ACC-M05-CITY-C25 | 城市行走不按步消耗时间；漫步会话不存档，reset后从港口入口重新开始 | 3,5,7 | covered | tests/flows/test_city_flow.gd::test_walking_costs_no_time_and_walk_session_is_not_saved |  |
| ACC-M05-CITY-C26 | 英文DOS 12行鼠标矩形判定（signed Y上下界矛盾） | 1,6 | not_applicable | — | 现代输入层只产生方向命令（city.md M3-A实施决策），不猜测原版鼠标矩形；英文原件该段不可满足，也不能推及中文版。 |
| ACC-M05-CITY-C27 | 城市侧栏4个菜单（输入行8..11）返回：AL=FF、先查港号与F0、正常返回留原地不自动走步 | 1,3 | covered | tests/flows/test_city_side_menu.gd::test_any_f0_date_byte_exits_before_move<br>tests/flows/test_city_side_menu.gd::test_invalid_move_value_does_not_move_or_trigger_step_after_side_menu<br>tests/flows/test_city_side_menu.gd::test_load_or_terminal_result_interrupts_without_move<br>tests/flows/test_city_side_menu.gd::test_menu_return_stays_in_place_without_moving<br>tests/flows/test_city_side_menu.gd::test_no_held_direction_means_no_move_and_no_random<br>tests/flows/test_city_side_menu.gd::test_ok_return_value_is_not_city_cost_or_direction<br>tests/flows/test_city_side_menu.gd::test_port_ff_exits_before_move<br>tests/flows/test_city_side_menu.gd::test_service_injects_handlers_into_walk<br>tests/flows/test_city_side_menu.gd::test_side_menu_in_front_of_door_stays_until_explicit_move |  |
| ACC-M05-CITY-C28 | 首次入场G/K前缀的随机预热 | 4 | blocked | — | 原版首次入场前缀由K13生产，随机预热次数未核实（NR-M3F-02），当前只诊断city.native_entry_prefix_unverified，不猜随机消耗。 |
| ACC-M05-CITY-C29 | 侧栏序号0..3未注入处理器或越界时不打开、不移动并诊断 | 1,2 | covered | tests/flows/test_city_side_menu.gd::test_unbound_and_out_of_range_side_menu_do_not_open_or_move |  |
| ACC-M05-CITY-C30 | 中文版城市侧栏4行到MENU26/27/28/选项及子流程的绑定、文案与港内禁用项 | 1,6 | blocked | — | MENU27/28港内全部子项已接入（#317）；MENU26按用户政策仍关闭，不能将全项标covered。 |
| ACC-M05-CITY-C31 | 城市空闲帧：主角不动时按帧调用 B469(-1) 更新人物，不走步、不判门 | 1,4,7 | covered | tests/flows/test_city_idle_frame.gd::test_idle_frame_period_matches_fmdrv_timer<br>tests/flows/test_city_idle_frame.gd::test_idle_frames_update_actors_like_direct_b469_without_step_or_door<br>tests/flows/test_city_idle_frame.gd::test_night_idle_frame_resets_actors_without_random<br>tests/flows/test_city_idle_frame.gd::test_ui_port_does_not_consume_or_warn_for_idle_frames |  |

## ACC-M05-NAV

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M05-NAV-C01 | 实际速度冻结极值向量与单次分数跨格 | 1,2 | covered | tests/unit/test_navigation.gd::test_motion_frozen_vector_extremes_and_single_fraction_crossing |  |
| ACC-M05-NAV-C02 | 面板估速两组低字阶段算例，与实际速度分离 | 2,6 | covered | tests/unit/test_navigation.gd::test_panel_two_frozen_low_word_stage_oracles_are_distinct_from_actual_speed<br>tools/tests/test_navigation.py::test_separate_table_and_panel_domains |  |
| ACC-M05-NAV-C03 | 中文面板表版本尾差（82/84/86/88）与扩展索引拒绝 | 2,6 | covered | tests/unit/test_navigation.gd::test_chinese_panel_table_keeps_version_specific_tail_and_rejects_extended_index |  |
| ACC-M05-NAV-C04 | 2×2四格阻挡、停船与方向回退 | 1,2 | covered | tests/unit/test_navigation.gd::test_four_tiles_blocking_stop_and_direction_fallback |  |
| ACC-M05-NAV-C05 | 局部贴边/切区失败按原值提交分数，不事务回滚 | 1,2,3 | covered | tests/unit/test_navigation.gd::test_local_edge_pin_direction_and_region_failure_fraction_commit |  |
| ACC-M05-NAV-C06 | 控制操作保留opaque位、view_reset只保留0100并置4000、合法游标0..3 | 1,3 | covered | tests/unit/test_navigation.gd::test_control_operations_preserve_opaque_route_bits_and_legal_cursor<br>tests/unit/test_navigation.gd::test_view_reset_preserves_only_0100_and_sets_4000 |  |
| ACC-M05-NAV-C07 | 生成世界网格运行时读回与版本特定风表 | 6 | covered | tests/data/test_navigation_content.gd::test_full_generated_world_grid_runtime_readback_and_version_specific_wind<br>tools/tests/test_navigation.py::test_reject_wrong_source_before_read |  |
| ACC-M05-NAV-C08 | 世界地图三分区拼接、篡改/尺寸拒绝与越界阻挡 | 2,6 | covered | tests/data/test_world_map.gd::test_constructor_copies_source_and_out_of_range_is_blocked<br>tests/data/test_world_map.gd::test_world_parts_stitch_rows_and_reject_tamper_and_bad_dimensions |  |
| ACC-M05-NAV-C09 | 手动航向只接受0..7，清锚与自动位；越界拒绝不写 | 1,2,3 | covered | tests/unit/test_navigation.gd::test_manual_heading_accepts_only_eight_directions_and_rejection_writes_nothing |  |
| ACC-M05-NAV-C10 | 停船切换锚位并保留原航向 | 1,3 | covered | tests/flows/test_voyage.gd::test_stop_toggles_anchor_without_destroying_previous_heading |  |
| ACC-M05-NAV-C11 | 玩家图只含已探索节点，不拒绝目的地 | 1,3 | covered | tests/unit/test_auto_pilot.gd::test_charted_filter_preserves_npc_route_and_does_not_reject_destination |  |
| ACC-M05-NAV-C12 | 目标整字写入、取消免费、stop只清auto；选点取消保留锚但不改旧目标 | 1,3 | covered | tests/flows/test_auto_pilot_flow.gd::test_destination_cancel_keeps_target_auto_but_retains_entry_anchor<br>tests/unit/test_auto_pilot.gd::test_whole_target_write_cancel_free_stop_and_heading_priority |  |
| ACC-M05-NAV-C13 | part_edge全部源边界向量；写回等于原目标仍算命中 | 2 | covered | tests/unit/test_auto_pilot.gd::test_part_edge_all_source_boundaries_against_transcribed_formula_vectors<br>tests/unit/test_auto_pilot.gd::test_part_edge_hit_kept_when_written_target_is_unchanged |  |
| ACC-M05-NAV-C14 | fill失败不检查返回，继续旧缓存；局部失败才停船 | 1,3 | covered | tests/flows/test_auto_pilot_flow.gd::test_failed_fill_uses_reachable_old_node_then_stops_on_arrival<br>tests/flows/test_auto_pilot_flow.gd::test_unknown_intermediate_node_stops_after_local_failure<br>tests/unit/test_auto_pilot.gd::test_player_no_local_route_stops_instead_of_raw_npc_waypoint |  |
| ACC-M05-NAV-C15 | retry只做flood+waypoint，成功只改航点，失败保留auto | 1,3 | covered | tests/flows/test_auto_pilot_flow.gd::test_retry_success_and_failure_never_use_part_edge_or_clip |  |
| ACC-M05-NAV-C16 | 多步路线经缓存节点到达目标（复用NPC FIFO，不用A*） | 1,5 | covered | tests/flows/test_auto_pilot_flow.gd::test_multi_step_route_from_departure_through_cached_nodes_to_target |  |
| ACC-M05-NAV-C17 | 自动到港菜单：已知港ID升序、取消、整字提交并存档往返；无大副不写不抽 | 1,3,4,7 | covered | tests/flows/test_auto_pilot_flow.gd::test_auto_port_cancel_and_id_order_then_wholeword_commit_roundtrip<br>tests/flows/test_sea_menu.gd::test_auto_port_without_first_mate_does_not_mutate_state_or_rng |  |
| ACC-M05-NAV-C18 | 任意点选择步幅24、objective保留、首个大副资格 | 1,2 | covered | tests/flows/test_auto_pilot_flow.gd::test_destination_stride24_and_objective_preserved_first_mate_first_match |  |
| ACC-M05-NAV-C19 | 到达目标后拒绝靠港即重开选点；取消仍走父步 | 1,5 | covered | tests/flows/test_auto_pilot_flow.gd::test_arrival_near_port_declined_then_ends_without_reopening_destination<br>tests/flows/test_voyage.gd::test_auto_arrival_ends_still_runs_npc_and_one_calendar_step |  |
| ACC-M05-NAV-C20 | 自动位优先于取消选点留下的锚位 | 1,3 | covered | tests/flows/test_auto_pilot_flow.gd::test_auto_has_priority_over_anchor_from_cancelled_picker |  |
| ACC-M05-NAV-C21 | 选点/到达期间服务替换，旧流程不写新状态 | 3,7 | covered | tests/flows/test_auto_pilot_flow.gd::test_auto_arrival_service_replacement_does_not_clear_auto_or_reopen_picker<br>tests/flows/test_auto_pilot_flow.gd::test_same_state_service_replacement_during_target_ui_stops_old_write |  |
| ACC-M05-NAV-C22 | 靠港12邻港候选：接受后继续、拒绝立即退出、未知标记不可见 | 1,3,6 | covered | tests/flows/test_voyage.gd::test_accept_a_then_refuse_b_keeps_a_commits_but_restores_no_port<br>tests/flows/test_voyage.gd::test_port_accept_continues_remaining_neighbors<br>tests/flows/test_voyage.gd::test_port_rejection_exits_without_prompting_second_neighbor<br>tests/flows/test_voyage.gd::test_reject_port_restores_no_port_and_unknown_marker_cannot_bypass_visibility |  |
| ACC-M05-NAV-C23 | 接受靠港清疾病与天气，保留公告位 | 3 | covered | tests/flows/test_voyage.gd::test_accept_port_clears_disease_weather_but_preserves_announcement_bits |  |
| ACC-M05-NAV-C24 | 登陆判定使用运行时地点，不移动舰队；开放陆地不伪造村落ID | 1,3 | covered | tests/flows/test_voyage.gd::test_landing_uses_explicit_runtime_site_and_preserves_fleet_position |  |
| ACC-M05-NAV-C25 | 中文海上菜单6项与登陆/在港门控、锚位切换零tick | 1,6 | covered | tests/flows/test_sea_menu.gd::test_six_chinese_commands_live_gates_and_anchor_toggle |  |
| ACC-M05-NAV-C26 | 英文DOS海上菜单8项（Gossip按unsigned AX<1退出等） | 1,6 | not_applicable | — | 版本差异：中文版6项（MAIN 2612E..261EC），英文同索引不能直接对应；不实现英文独有入口。 |
| ACC-M05-NAV-C27 | 航速投影随实际货物/船员变化后真实移动 | 1,3 | covered | tests/flows/test_voyage.gd::test_normal_service_projection_tracks_domain_cargo_and_crew_changes_then_moves |  |
| ACC-M05-NAV-C28 | moved事件报告分数步成功与真实碰撞失败，不推进日历 | 3,5 | covered | tests/flows/test_voyage.gd::test_moved_event_reports_fractional_success_and_actual_collision_failure |  |
| ACC-M05-NAV-C29 | 海上视区初始化、严格单格滚动与望远镜半径上限 | 2 | covered | tests/unit/test_sea_view.gd::test_initialize_and_strict_one_cell_scroll_keep_world_coordinates<br>tests/unit/test_sea_view.gd::test_radius_multiplies_word_before_max_and_caps_before_telescope |  |
| ACC-M05-NAV-C30 | 未接NPC阶段只诊断一次，仍完成父步 | 1,5 | covered | tests/flows/test_voyage.gd::test_unwired_npc_stage_diagnoses_once_and_preserves_parent_step |  |
| ACC-M05-NAV-C31 | 点击/触屏输入回放与方向输入得到同一核心状态与随机 | 4,5 | covered | tests/game/test_travel_input.gd::test_sea_click_inputs_replay_fractional_moves_without_autopilot_or_rng_change |  |
| ACC-M05-NAV-C32 | 共享路径有限边界见证：最近节点扫描623项、同格写窗口原点、不可达8000无超时 | 2 | not_applicable | — | 这些是NPC与玩家共用路径实现的内部边界，由ACC-M08-NPC族逐项覆盖（tests/unit/test_npc.gd、test_npc_oracle.gd）；本族只验玩家图过滤与自动航行接入（C11..C16）。 |
| ACC-M05-NAV-C33 | DOS实际载重负乘后的完整DX/除法链 | 2 | covered | tests/unit/test_navigation.gd::test_panel_two_frozen_low_word_stage_oracles_are_distinct_from_actual_speed |  |
| ACC-M05-NAV-C34 | 遭遇/暴风/缺粮与自动航行的组合停止门 | 1 | covered | tests/flows/test_auto_pilot_flow.gd::test_only_original_sites_clear_auto_navigation |  |
| ACC-M05-NAV-C35 | 手动航行每步靠近港口不自动提示靠港（与原版一致） | 1 | covered | tests/flows/test_voyage.gd::test_manual_step_beside_port_never_prompts_port_call |  |

## ACC-M05-SEAMS

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M05-SEAMS-C01 | CITY-INPUT-MOVE：有效港号/日期门→输入→移动→提示/门判定；输入期读档中断 | 1,3 | covered | tests/flows/test_city_flow.gd::test_entry_date_gate_rejects_byte_240_fields_but_ignores_year<br>tests/flows/test_city_flow.gd::test_harbor_is_building_preserves_return_position_and_hook_once<br>tests/flows/test_city_prompts.gd::test_load_during_input_interrupts_without_random_or_actor_update |  |
| ACC-M05-SEAMS-C02 | BUILDING-COST:00..11：开放先分配成本，关闭0成本，取消保留成本 | 1,2,4 | covered | tests/flows/test_building_visit.gd::test_closed_buildings_cost_zero_without_draw_move_or_hook<br>tests/flows/test_building_visit.gd::test_twelve_open_buildings_draw_once_before_hooks_and_cancel_keeps_cost |  |
| ACC-M05-SEAMS-C03 | DEPARTURE-TO-SEA提交顺序：日志→航海日0→航向8→清锚→食水→无港 | 1,2,3,6 | covered | tests/flows/test_harbor.gd::test_departure_accumulator_boundary_and_confirmed_commit |  |
| ACC-M05-SEAMS-C04 | 拒绝出航/零补给不提交出港，但Harbor入口成本保留 | 1,3 | covered | tests/flows/test_building_visit.gd::test_harbor_sail_consumes_entry_cost_before_leaving_and_decline_keeps_it<br>tests/flows/test_harbor.gd::test_departure_decline_and_zero_supplies_leave_state |  |
| ACC-M05-SEAMS-C05 | 出港后下一迭代进入海上分支：不重入日入口剧情、位置不重摆 | 1,3,5 | covered | tests/flows/story/test_sea_day_hook.gd::test_noon_departure_skips_but_sea_load_reruns_once<br>tests/flows/test_voyage.gd::test_departure_preserves_position_and_city_cost_then_stopped_step_costs_one |  |
| ACC-M05-SEAMS-C06 | PORTCALL-TO-CITY：港号改变后仍完成当前海上父层剩余阶段 | 1,3,5 | covered | tests/flows/test_voyage.gd::test_explicit_port_accept_finishes_time_and_world_before_arrived<br>tests/flows/test_voyage.gd::test_menu_port_call_finishes_single_tick |  |
| ACC-M05-SEAMS-C07 | 无港FF立即退出无到港效果；接受A拒绝B保留A的提交 | 1,3 | covered | tests/flows/test_voyage.gd::test_accept_a_then_refuse_b_keeps_a_commits_but_restores_no_port<br>tests/flows/test_voyage.gd::test_reject_port_restores_no_port_and_unknown_marker_cannot_bypass_visibility |  |
| ACC-M05-SEAMS-C08 | LANDING-SAIL-WAIT：选点取消不写、Wait保留坐标/航向、登陆不挪舰队 | 1,3,4 | covered | tests/flows/test_sea_menu.gd::test_landing_picker_cancel_does_not_write_or_take_business_random<br>tests/flows/test_sea_menu.gd::test_landing_wait_returns_landed_after_one_tick_and_reopen_skips_entry_confirm<br>tests/flows/test_voyage.gd::test_landing_uses_explicit_runtime_site_and_preserves_fleet_position |  |
| ACC-M05-SEAMS-C09 | LOAD-SAVE-UNWIND：F0不是240tick；建筑回调读档不加成本；读档只恢复日期 | 1,5,7 | covered | tests/flows/test_building_visit.gd::test_load_from_hook_unwinds_before_cost_is_added_but_keeps_draw<br>tests/flows/test_sea_time.gd::test_fresh_loaded_state_restores_date_without_replaying_old_work<br>tests/flows/test_voyage.gd::test_loading_during_input_exits_before_old_movement_and_parent_tick |  |
| ACC-M05-SEAMS-C10 | SEA-BATTLE-TIME：战斗与父层计时、终止门 | 1,5 | covered | tests/flows/test_voyage.gd::test_partial_battle_return_resets_sequence_for_next_encounter_after_parent_step<br>tests/flows/test_voyage.gd::test_tick_62_encounter_completes_one_round_before_night_and_skips_parent_inc |  |
| ACC-M05-SEAMS-C11 | MANUAL-AUTO-WAYPOINT：自动路线逐步推进；取消选点保留锚与旧目标 | 1,3 | covered | tests/flows/test_auto_pilot_flow.gd::test_destination_cancel_keeps_target_auto_but_retains_entry_anchor<br>tests/flows/test_auto_pilot_flow.gd::test_multi_step_route_from_departure_through_cached_nodes_to_target |  |
| ACC-M05-SEAMS-C12 | 建筑返回保留城市上下文：坐标不回滚、不重新入港 | 3 | covered | tests/flows/test_city_flow.gd::test_harbor_is_building_preserves_return_position_and_hook_once |  |
| ACC-M05-SEAMS-C13 | 四控制位：0100初值随存档保留、视区重置保留、整字写清除；0008/0400/1000导入原样保留 | 3,7 | covered | tests/unit/test_navigation.gd::test_opaque_route_bits_survive_save_dictionary_and_whole_word_reset_clears_them<br>tests/unit/test_navigation.gd::test_view_reset_preserves_only_0100_and_sets_4000 |  |
| ACC-M05-SEAMS-C14 | 唯一状态所有者：回调或输入采用新状态后旧栈不写 | 3,7 | covered | tests/flows/test_auto_pilot_flow.gd::test_same_state_service_replacement_during_target_ui_stops_old_write<br>tests/flows/test_sea_time.gd::test_callback_adopting_loaded_state_aborts_old_stack_without_advancing_new_state<br>tests/flows/test_voyage.gd::test_world_callback_adoption_returns_load_and_closes_old_calendar |  |
| ACC-M05-SEAMS-C15 | 读档后城市从港口入口重新开始，漫步状态不存档 | 3,7 | covered | tests/flows/test_city_flow.gd::test_walking_costs_no_time_and_walk_session_is_not_saved |  |
| ACC-M05-SEAMS-C16 | 接缝随机：建筑入口恰一次R3，选点取消不取业务随机 | 4 | covered | tests/flows/test_building_visit.gd::test_twelve_open_buildings_draw_once_before_hooks_and_cancel_keeps_cost<br>tests/flows/test_sea_menu.gd::test_landing_picker_cancel_does_not_write_or_take_business_random |  |
| ACC-M05-SEAMS-C17 | DOS战略追赶无宿主等待：墙钟延迟不改变游戏时间 | 5 | covered | tests/flows/test_sea_time.gd::test_host_wall_clock_delays_do_not_change_game_ticks_catchup_or_random |  |
| ACC-M05-SEAMS-C18 | 原异常槽（slot5/6/7）读取反例：非法路线游标诊断拒绝 | 1,2 | covered | tests/unit/test_navigation.gd::test_control_operations_preserve_opaque_route_bits_and_legal_cursor |  |
| ACC-M05-SEAMS-C19 | 登陆后额外地点父层与读档恢复登陆点 | 1,7 | covered | tests/flows/test_r7_voyage_boundaries.gd::test_desert_landing_wait_reload_reopens_landing_menu |  |
| ACC-M05-SEAMS-C20 | 靠港奖励（共享属性按次奖励） | 1,3 | blocked | — | 未接入：voyage.port_rewards_unwired（#152 第一节）。R6已核靠港奖励公式、主角与名册槽顺序、升级属性随机及取消语义（codex-r6-port-arrival-rewards.md）；父层结算与服务接缝尚未实现。 |

## ACC-M06-BANK

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M06-BANK-C01 | 存款：现金≤1000拒(100)、H≥10000拒(101)、H<0拒(102)；上限min(cash,1000000-B)；提交写非负商余 | 1,2 | covered | tests/flows/test_bank_flow.gd::test_deposit_can_spend_last_gold_and_withdraw_final_cap_rejects_whole_amount<br>tests/unit/test_bank.gd::test_frozen_bank_amounts_encodings_limits_and_messages |  |
| ACC-M06-BANK-C02 | 取款：B<1拒、现金>599999900拒；cash+q>600000000整笔拒(109)，两个阈值不同 | 1,2 | covered | tests/flows/test_bank_flow.gd::test_deposit_can_spend_last_gold_and_withdraw_final_cap_rejects_whole_amount<br>tests/unit/test_bank.gd::test_frozen_bank_amounts_encodings_limits_and_messages |  |
| ACC-M06-BANK-C03 | 借款：B>0拒(111)、H≤-100·rank²-10拒(113)、现金≥1000000显示112但不拒；上限10000·rank²+B+1000；负整百存L=100 | 1,2,3 | covered | tests/flows/test_bank_flow.gd::test_million_warning_does_not_prevent_borrow_or_repay_clear<br>tests/unit/test_bank.gd::test_frozen_bank_amounts_encodings_limits_and_messages |  |
| ACC-M06-BANK-C04 | 还款：B≥0拒(118)；上限min(cash,-B)；清零写H=0,L=0，余债提示117 | 1,2,3 | covered | tests/flows/test_bank_flow.gd::test_million_warning_does_not_prevent_borrow_or_repay_clear<br>tests/flows/test_bank_flow.gd::test_repay_interest_only_while_debt_remains<br>tests/unit/test_bank.gd::test_frozen_bank_amounts_encodings_limits_and_messages |  |
| ACC-M06-BANK-C05 | 四命令金额取消/零输入不改现金，保留非规范H/L编码 | 1,3 | covered | tests/flows/test_bank_flow.gd::test_all_four_command_cancels_preserve_noncanonical_encoding |  |
| ACC-M06-BANK-C06 | 等值债务的两种H/L编码借款资格不同，不统一规范化 | 2,3 | covered | tests/unit/test_bank.gd::test_same_debt_different_encoding_preserves_loan_gate |  |
| ACC-M06-BANK-C07 | 银行四命令提交不抽随机、不推进模拟日历 | 4,5 | covered | tests/flows/test_bank_flow.gd::test_four_commits_draw_no_random_and_never_advance_calendar |  |
| ACC-M06-BANK-C08 | 非规范负整百债务存档读档后保持H=-10/L=100并继续拒借 | 3,7 | covered | tests/flows/test_bank_flow.gd::test_noncanonical_debt_survives_save_and_still_blocks_borrow |  |
| ACC-M06-BANK-C09 | 月结银行写回：hundreds限s16、remainder限0..255，越界拒写且不改现金 | 2,3 | covered | tests/flows/test_nation_service.gd::test_bank_write_boundaries_and_chinese_investigation_counter |  |
| ACC-M06-BANK-C10 | 月结港口与银行：余数丢弃、银行整百、旧季许可证清除（与命令内编码规则不同） | 2,3 | covered | tests/flows/test_nation_service.gd::test_monthly_ports_discard_remainder_bank_floor_and_old_season_permits |  |
| ACC-M06-BANK-C11 | 王宫资助金：aid=0拒；预计现金>600000000拒并保留aid；恰等于接受；现金+=1000·aid后清零，有符号低32位比较 | 1,2,3 | covered | tests/flows/test_facility_commands.gd::test_gold_over_cap_refuses_but_equal_pays_and_clears_aid<br>tests/flows/test_facility_commands.gd::test_palace_gold_compares_signed_low_32_sum_and_wraps_payment |  |
| ACC-M06-BANK-C12 | 王宫资助显示等待中读档：旧/新状态都不付款；提示金额按千 | 1,3,6 | covered | tests/flows/test_facility_boundaries.gd::test_gold_hint_uses_thousands_and_defection_wait_precedes_commit<br>tests/flows/test_facility_boundaries.gd::test_gold_load_during_display_cannot_pay_either_state |  |
| ACC-M06-BANK-C13 | 月度资助：友好≥130按trunc(X/3000)增长后封顶100、<70清零、中间不变，中文字节回绕先于封顶 | 2,4 | covered | tests/unit/test_nation_math.gd::test_chinese_aid_byte_wrap_before_caps_and_signed_profit |  |
| ACC-M06-BANK-C14 | 国家情报：名单取消/确认否(87)/现金<100(163)均不扣；扣100后显示取消不退款不重算 | 1,3 | covered | tests/flows/test_facility_boundaries.gd::test_guild_no_and_poor_keep_money_and_cached_information<br>tests/flows/test_facility_commands.gd::test_guild_info_cancel_after_payment_does_not_refund_or_recompute |  |
| ACC-M06-BANK-C15 | 国家情报完整显示：读月结缓存利润，目标国88/无目标853、港口89，不抽随机不推进日历 | 4,5,6 | covered | tests/flows/test_facility_commands.gd::test_guild_info_full_display_reads_cache_texts_without_rng_or_time |  |
| ACC-M06-BANK-C16 | 月利润：欧洲只计一次，海盗均值有符号后按无符号字存储 | 2,6 | covered | tests/flows/test_bank_flow.gd::test_borrow_limit_and_debt_arguments<br>tests/flows/test_bank_flow.gd::test_million_warning_does_not_prevent_borrow_or_repay_clear<br>tests/flows/test_nation_service.gd::test_profit_weight_and_signed_pirate_mean_store_as_unsigned_words |  |
| ACC-M06-BANK-C17 | 王宫MENU55子接口：地区觐见、国书、免税证 | 1,3,6 | covered | tests/flows/economy/test_palace_power.gd::test_east_africa_and_eastern_regions_need_route_chain<br>tests/flows/economy/test_palace_power.gd::test_income_threshold_divisor_and_colonial_double<br>tests/flows/economy/test_palace_power.gd::test_region_pages_seven_rows_then_income_and_returns_to_list |  |
| ACC-M06-BANK-C18 | 宿主计时器维度 | 5 | not_applicable | — | 设施/经济业务不读取宿主计时器；宿主计时只在K13呈现层（ACC-M13-INPUT/ACC-X-DEVICE）。模拟时间维度由同族其他用例核验。 |
| ACC-M06-BANK-C19 | 最后空槽授予及袋满拒绝 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_grant_writer_last_empty_and_full_rejection |  |
| ACC-M06-BANK-C20 | 纯规则入口存在 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_permit_rules_exist |  |
| ACC-M06-BANK-C21 | 三声望门分别失败及无符号相等边界 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_privateer_fame_gates_and_precedence |  |
| ACC-M06-BANK-C22 | 发行国取当前港及MENU55国籍禁用门 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_menu_nationality_and_port_issuer |  |
| ACC-M06-BANK-C23 | 私掠成功原消息顺序、不扣款且完成回环 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_privateer_success_last_slot_messages_and_loop |  |
| ACC-M06-BANK-C24 | 私掠已持有/袋满/声望失败不写状态 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_privateer_failures_show_original_messages |  |
| ACC-M06-BANK-C25 | 免税爵位价格及signed资金低WORD比较 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_tax_price_and_payment_width |  |
| ACC-M06-BANK-C26 | 免税付费和免费授予 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_tax_paid_and_rank_free_success |  |
| ACC-M06-BANK-C27 | 免税两次确认取消与资金不足不授予 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_tax_confirm_cancels_and_insufficient_cash<br>tests/flows/economy/test_palace_grants.gd::test_tax_insufficient_cash_878_spoken_by_advisor |  |
| ACC-M06-BANK-C28 | 势力八行地域列表及选后占位 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_power_table_and_placeholder_return<br>tests/flows/economy/test_palace_power.gd::test_region_pages_seven_rows_then_income_and_returns_to_list |  |
| ACC-M06-BANK-C29 | 任务ready只在true时进入MENU55 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_meet_ruler_consumes_only_ready_result |  |
| ACC-M06-BANK-C30 | 换档后不向旧状态授予 | 1,3,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_owner_replacement_before_grant_has_no_write |  |
| ACC-M06-BANK-C31 | 银行业务、完整势力窗口及王宫其他业务整合 | 1,2,3,4,5,6,7 | covered | tests/flows/economy/test_m5d_bank_integration.gd::test_bank_command_then_palace_power_window_only_changes_bank_fields |  |
| ACC-M06-BANK-C32 | MENU55的choose等待消费R100，其余随机流不变 | 1,4,6 | covered | tests/flows/economy/test_palace_grants.gd::test_menu_waits_consume_only_main_choose_units |  |
| ACC-M06-BANK-C33 | 王宫势力窗口选择势力后的真实语义 | 1,3,6 | blocked | — | 研究未发布势力选择后的后续显示与效果，实现只诊断后返回MENU55（占位）；缺口记在#152，研究补证前不能映射测试。 |

## ACC-M06-DISPATCH

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M06-DISPATCH-C01 | 11个普通父菜单与补给港：选择器FF/255退出、子命令返回零回环；码头/补给港非零AX交外层 | 1 | covered | tests/flows/app/test_facility_parent.gd::test_each_parent_cancel_and_ordinary_return_protocol |  |
| ACC-M06-DISPATCH-C02 | 40个普通命令+补给港3变体的分派表与研究索引逐项对应（中文菜单位置及MENU.DAT文案ID），12个设施根且建筑7空位 | 2,6 | covered | tests/flows/app/test_facility_parent.gd::test_dispatch_table_counts_and_labels_follow_research_index |  |
| ACC-M06-DISPATCH-C03 | 未知(设施,命令)诊断economy.command_not_implemented并CANCELLED，不写状态不抽随机 | 1,4 | covered | tests/flows/app/test_facility_parent.gd::test_unknown_command_is_diagnosed_and_cancelled_without_writes_or_rng |  |
| ACC-M06-DISPATCH-C04 | 中文旅馆第3项（就寝）退出父菜单，第1项回环（中文2DFB7 selector2，不套英文selector0） | 1,6 | covered | tests/flows/app/test_facility_parent.gd::test_chinese_lodge_third_selector_exits_but_first_loops |  |
| ACC-M06-DISPATCH-C05 | 船厂驱逐与占卜资金不足直接离开设施，不再显示父菜单 | 1 | covered | tests/flows/app/test_facility_parent.gd::test_shipyard_expel_and_fortune_insufficient_leave_without_extra_menu |  |
| ACC-M06-DISPATCH-C06 | 无现役船时屏蔽买卖/招募/解雇/出航/补给；被屏蔽项不分派不抽随机 | 1,4 | covered | tests/flows/app/test_facility_parent.gd::test_disabled_ship_commands_do_not_dispatch_or_draw_rng |  |
| ACC-M06-DISPATCH-C07 | 首都锚泊与旅馆港口情报掩码互补；非法港口ID按非首都处理 | 1,2 | covered | tests/flows/app/test_facility_parent.gd::test_capital_moor_and_lodge_info_masks_are_complementary |  |
| ACC-M06-DISPATCH-C08 | 设施营业时间边界与中文个人关系准入不抽随机 | 2,4 | covered | tests/flows/app/test_facility_parent.gd::test_opening_edges_and_chinese_relation_random_order<br>tests/flows/app/test_hostile_entry.gd::test_hostile_event_capture_confiscates_and_skips_facility<br>tests/flows/app/test_hostile_entry.gd::test_hostile_event_escape_keeps_state<br>tests/flows/app/test_hostile_entry.gd::test_palace_capture_confiscates_money_bank_and_sets_relation<br>tests/flows/app/test_hostile_entry.gd::test_palace_escape_skips_menu_without_changes<br>tests/flows/app/test_hostile_entry.gd::test_reload_during_capture_message_does_not_commit_to_either_state<br>tests/flows/app/test_hostile_entry.gd::test_warning_admits_facility_after_message_838<br>tests/unit/test_hostile_entry_rules.gd::test_confiscation_uses_thirty_two_bit_wrap_and_signed_division<br>tests/unit/test_hostile_entry_rules.gd::test_palace_bank_keeps_one_fifth_with_word_and_byte_writeback<br>tests/unit/test_hostile_entry_rules.gd::test_port_score_is_sixteen_bit_but_palace_score_wraps_byte |  |
| ACC-M06-DISPATCH-C09 | 父菜单与分派后的子命令不推进模拟日历；外层设施时长由K13每次入口计一次 | 5 | covered | tests/flows/app/test_facility_parent.gd::test_parent_menus_and_dispatched_commands_never_advance_calendar |  |
| ACC-M06-DISPATCH-C10 | 船厂驱逐当日旗标：存档读档后仍拒入且不分派，日结清除后恢复 | 3,7 | covered | tests/flows/app/test_facility_parent.gd::test_shipyard_expulsion_survives_save_until_daily_reset<br>tests/flows/test_harbor.gd::test_shipyard_expulsion_is_visible_until_daily_reset |  |
| ACC-M06-DISPATCH-C11 | 子命令等待中读档：父层立即卸栈返回LOAD_REQUESTED，不再显示菜单 | 1,3 | covered | tests/flows/app/test_facility_parent.gd::test_load_during_command_unwinds_parent_without_another_menu |  |
| ACC-M06-DISPATCH-C12 | 酒馆女侍命令的AEEE人物getter与父层掩码 | 1,6 | covered | tests/flows/test_r7_pub.gd::test_waitress_reachable_only_at_first_eligible_current_port<br>tests/flows/test_waitress_old_pointer.gd::test_null_old_pointer_reads_runtime_string_bit_and_passes<br>tests/flows/test_waitress_old_pointer.gd::test_old_waitress_bit01_clear_hides_next_and_resets_pointer<br>tests/flows/test_waitress_old_pointer.gd::test_old_waitress_bit01_set_passes_and_no_candidate_clears_pointer<br>tests/flows/test_waitress_old_pointer.gd::test_plain_hero_always_gets_first_candidate |  |
| ACC-M06-DISPATCH-C13 | 建筑7（学者/收藏家住处）父层分派到居民类型0..3 | 1,6 | covered | tests/flows/world/test_skill_teaching.gd::test_gunnery_resident_decline_says_farewell_without_commit<br>tests/flows/world/test_skill_teaching.gd::test_resident_first_question_declined_only_says_farewell<br>tests/flows/world/test_skill_teaching.gd::test_resident_known_skill_shortfall_and_poverty_paths<br>tests/flows/world/test_skill_teaching.gd::test_survey_resident_teaches_after_farewell |  |
| ACC-M06-DISPATCH-C14 | 王宫爵位9且选项开启时中文2FE50 AX0F保存/终止 | 1,7 | blocked | — | FacilityMenuFlow 已在王宫、爵位9、选项1开启时产生 GAME_OVER(15, reason=ending)，EndingFlow 已处理0F保存与生涯演出。tests/flows/app/test_ending_flow.gd::test_duke_masks_and_bound_extra_then_modern_career_card 覆盖0F后半链；尚缺从王宫父层准入条件组合到保存/取消/终止的完整本编号联动映射，保留 blocked。 |
| ACC-M06-DISPATCH-C15 | 宿主计时器维度 | 5 | not_applicable | — | 设施/经济业务不读取宿主计时器；宿主计时只在K13呈现层（ACC-M13-INPUT/ACC-X-DEVICE）。模拟时间维度由同族其他用例核验。 |

## ACC-M06-SERVICE

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M06-SERVICE-C01 | 招募：全额退款仍设当日位、不重置访问气氛；输入取消保留当日位/现金/船员 | 1,3 | covered | tests/flows/test_pub_flow.gd::test_recruit_full_refund_still_sets_daily_flag_and_does_not_reset_visit_mood<br>tests/flows/test_pub_flow.gd::test_recruit_input_cancel_preserves_daily_flag_money_and_crew |  |
| ACC-M06-SERVICE-C02 | 招募：满员或现金<10在输入和随机前拒绝；外港按主角爵位与池消息 | 1,2,4 | covered | tests/flows/test_pub_flow.gd::test_recruit_foreign_port_uses_hero_rank_and_pool_messages<br>tests/flows/test_pub_flow.gd::test_recruit_full_or_cash_below_ten_rejects_without_input_or_random |  |
| ACC-M06-SERVICE-C03 | 解雇：输入取消保留先前船上的已提交变更，不退招募费 | 1,3 | covered | tests/flows/test_pub_flow.gd::test_dismiss_cancel_input_retains_previous_ship_change |  |
| ACC-M06-SERVICE-C04 | 请客：数量取消不扣款，确认后付款且气氛min(100,…)截断；招募上限与有符号付款/退款截断 | 1,2 | covered | tests/flows/test_pub_flow.gd::test_treat_cancel_then_payment_preserves_mood_and_missing_waitress_is_safe<br>tests/unit/test_facility_rules.gd::test_pub_truncation_and_signed_payment_refund |  |
| ACC-M06-SERVICE-C05 | 请客的王宫邀请段：公共章字节0且B16或B17置位、B18清零时对白409/410+国籍/416并置B17；不抽随机 | 1,3 | covered | tests/flows/story/test_royal_invitation.gd::test_pub_invitation_gate_rejects_offer_active_task_and_no_eligibility<br>tests/flows/story/test_royal_invitation.gd::test_treat_arms_flag17_after_reply_without_rng_and_repeats_while_armed<br>tests/flows/story/test_royal_invitation.gd::test_treat_cancel_writes_nothing |  |
| ACC-M06-SERVICE-C06 | 交谈对象：饮酒留在子菜单、现金不足不改忠诚；聘用预检→R20→R3后回正确菜单，不预扣工资 | 1,4 | covered | tests/flows/test_pub_flow.gd::test_person_drink_stays_in_submenu_and_insufficient_cash_does_not_change_loyalty<br>tests/flows/test_pub_flow.gd::test_pub_hire_accepts_or_declines_then_returns_to_correct_menu |  |
| ACC-M06-SERVICE-C07 | 酒馆人物池扩展必须显式声明，原版池不被扩展内容改写 | 6 | covered | tests/flows/test_pub_flow.gd::test_person_pool_requires_explicit_extension_declaration |  |
| ACC-M06-SERVICE-C08 | 酒馆任务原生分支：取消/无候选/门失败不强制任务不抽随机；饮酒先付后判任务，拒图不退款 | 1,4 | covered | tests/flows/story/test_story_tasks.gd::test_pub_drink_pays_before_task_map_refusal_without_ordinary_loyalty<br>tests/flows/story/test_story_tasks.gd::test_pub_task_cancel_absent_candidate_and_failed_gate_uses_ordinary_gossip |  |
| ACC-M06-SERVICE-C09 | 酒馆交谈与旅馆传闻的ST对话业务 | 1,6 | covered | tests/flows/test_r7_pub.gd::test_fallback_equal_economy_selects_goods_with_conditional_region_draws<br>tests/flows/test_r7_pub.gd::test_gossip_uses_first_eligible_person_and_original_parameter_order<br>tests/flows/test_r7_pub.gd::test_lodge_meet_uses_fixed_two_draws<br>tests/flows/test_r7_pub.gd::test_lodge_own_crew_answers_one_of_three_lines<br>tests/flows/test_r7_pub.gd::test_nation_scan_stops_at_first_valid_nonzero_draw<br>tests/flows/test_r7_review1_pub.gd::test_extension_port_rumor_diagnoses_before_random_draws<br>tests/flows/test_r7_review1_pub.gd::test_nonpositive_commerce_treat_diagnoses_without_rumor_draws<br>tests/flows/test_r7_review1_pub.gd::test_treat_strength_boundaries_reach_real_rumor_branch |  |
| ACC-M06-SERVICE-C10 | 普通女侍：选择、一次入口费、交谈、送礼、发现故事与调查 | 1,3,4 | covered | tests/flows/fleet/test_r7_investigation.gd::test_completed_inactive_class_reports_all_and_clears<br>tests/flows/fleet/test_r7_investigation.gd::test_nation_and_class_cancel_have_no_delay_draw<br>tests/flows/fleet/test_r7_investigation.gd::test_replacement_during_report_returns_load_without_clearing_request<br>tests/flows/fleet/test_r7_investigation.gd::test_request_threshold_and_single_delay_draw<br>tests/flows/test_r7_pub.gd::test_chat_uses_strict_old_favor_and_preference_increment<br>tests/flows/test_r7_pub.gd::test_gift_all_preferences_and_categories<br>tests/flows/test_r7_pub.gd::test_story_token_is_shared_and_high_preference_reopens_it<br>tests/flows/test_r7_pub.gd::test_waitress_cancel_keeps_single_entry_payment<br>tests/flows/test_r7_pub.gd::test_waitress_gift_without_items_speaks_by_role<br>tests/flows/test_r7_pub.gd::test_waitress_investigation_low_favor_speaks_533<br>tests/flows/test_r7_pub.gd::test_waitress_story_reply_and_category_reaction<br>tests/flows/test_r7_pub.gd::test_waitress_story_without_discoveries_speaks_312<br>tests/flows/test_r7_review1_pub.gd::test_gift_caps_favor_and_message_325_requires_old_favor_and_double_bonus<br>tests/flows/test_r7_review1_pub.gd::test_invalid_objective_diagnoses_without_blocking_cargo_coordinates_or_completion<br>tests/flows/test_r7_review1_pub.gd::test_missing_story_definition_diagnoses_without_favor_change<br>tests/flows/test_r7_review1_pub.gd::test_registered_bag_id_with_missing_definition_diagnoses<br>tests/flows/test_r7_review1_pub.gd::test_unknown_bag_item_diagnoses_and_keeps_valid_gift_available |  |
| ACC-M06-SERVICE-C11 | 赌博入场：拒绝仍消耗头像抽取但无赌注/洗牌；零现金在菜单、头像和随机前拒绝 | 1,4 | covered | tests/flows/test_gambling_flow.gd::test_entry_decline_consumes_portraits_without_stake_or_shuffle<br>tests/flows/test_gambling_flow.gd::test_zero_cash_draws_face_says_no_money_and_skips_menu |  |
| ACC-M06-SERVICE-C12 | 21点：48组冻结结算、四种子洗牌牌序与随机序列；DOS取消要牌后结算保留赌注 | 1,2,4 | covered | tests/flows/test_gambling_flow.gd::test_blackjack_dos_cancel_hits_and_settlement_keeps_stake<br>tests/unit/test_gambling.gd::test_blackjack_48_frozen_settlements<br>tests/unit/test_gambling.gd::test_shuffle_four_seeds_card_ids_and_rng_sequence |  |
| ACC-M06-SERVICE-C13 | 骰子：结算与加注内核、512组比较保持原参与者顺序、静态合同非对称平局 | 2,4 | covered | tests/unit/test_gambling.gd::test_dice_512_frozen_comparisons_preserve_original_participant_order<br>tests/unit/test_gambling.gd::test_dice_settlement_and_raise_frozen_kernels<br>tests/unit/test_gambling.gd::test_dice_static_contract_asymmetric_ties_not_covered_by_512 |  |
| ACC-M06-SERVICE-C14 | 骰子保留阶段取消FF在索引前结束选择，只锁定待定标志（原版越界写入按DEC-DEFECTS修复） | 1,3 | covered | tests/flows/test_gambling_flow.gd::test_dice_cancel_ends_selection_before_index_and_locks_only_pending_flags |  |
| ACC-M06-SERVICE-C15 | 骰子：不保留时抽15次、零转换不重排；NPC保留标记配对并保留旧未配对标志 | 2,4 | covered | tests/flows/test_gambling_flow.gd::test_dice_no_hold_draws_fifteen_and_zero_conversion_does_not_resort<br>tests/flows/test_gambling_flow.gd::test_npc_hold_marks_pairs_one_and_keeps_old_unmatched_flags |  |
| ACC-M06-SERVICE-C16 | 补给：装/卸/取消提交，卸货无退款，沿用活体港口价格 | 1,3 | covered | tests/flows/test_harbor.gd::test_supply_commit_cancel_dump_and_live_inherited_price |  |
| ACC-M06-SERVICE-C17 | 补给数字取消与无现金只读 | 1 | covered | tests/flows/test_harbor.gd::test_supply_number_cancel_and_no_money_are_read_only |  |
| ACC-M06-SERVICE-C18 | 补给价格低16位有符号除法；异常负价诊断且不改现金、库存和随机 | 2,4 | covered | tests/flows/test_harbor.gd::test_abnormal_negative_price_is_diagnosed_without_cash_stock_or_rng_changes<br>tests/flows/test_harbor.gd::test_supply_price_keeps_low_word_signed_division |  |
| ACC-M06-SERVICE-C19 | 补给写入器超舱拒绝不触库存；满舱补给不变 | 2,3 | covered | tests/flows/test_harbor.gd::test_full_hold_and_overlong_rename_leave_state<br>tests/flows/test_harbor.gd::test_supply_writer_rejects_over_capacity_without_touching_inventory |  |
| ACC-M06-SERVICE-C20 | 补给港沿上次普通港价格指针，开局零近指针取固定原数据；补给港设施按现金部分上限 | 3,6 | covered | tests/flows/test_harbor.gd::test_loaded_regular_port_binds_live_price_but_sea_start_uses_zero_pointer<br>tests/flows/test_harbor.gd::test_supply_port_facility_preserves_price_reference_and_partial_cash_limit |  |
| ACC-M06-SERVICE-C21 | 出航：航行船员累加器边界，确认后出港且不额外推进时间；拒绝或零补给不写 | 1,2,5 | covered | tests/flows/test_harbor.gd::test_departure_accumulator_boundary_and_confirmed_commit<br>tests/flows/test_harbor.gd::test_departure_decline_and_zero_supplies_leave_state |  |
| ACC-M06-SERVICE-C22 | 补给港改名：旧档缺字段、重名恢复、取消回父层退出、成功保留并存档往返；中文8字节（4汉字） | 1,3,6,7 | covered | tests/flows/test_harbor.gd::test_full_hold_and_overlong_rename_leave_state<br>tests/flows/test_harbor.gd::test_rename_four_chinese_characters_fits_eight_character_limit<br>tests/flows/test_harbor.gd::test_rename_old_save_missing_custom_and_duplicate_cancel_success |  |
| ACC-M06-SERVICE-C23 | 扩展内容包港口原名未绑定K04时的重名比较 | 6 | blocked | — | core/flows/economy/supply_port_rename_flow.gd TODO(needs-research)：新内容包原名未绑定K04；归#152 第四节坏档/越界保守策略研究批。 |
| ACC-M06-SERVICE-C24 | 旅馆就寝：免费请求、设rest位，不推进时间不抽随机并退出父层 | 1,4,5 | covered | tests/flows/test_facility_commands.gd::test_lodge_rest_is_free_request_without_time_or_random_and_exits_parent |  |
| ACC-M06-SERVICE-C25 | 旅馆交谈：对面酒馆过滤、无单挑、嵌套取消；聘用忽略酒馆忠诚门，满员先于随机拒绝，否/资格失败不改 | 1,4 | covered | tests/flows/test_facility_boundaries.gd::test_lodge_full_roster_rejects_before_random<br>tests/flows/test_facility_boundaries.gd::test_lodge_hire_ignores_pub_loyalty_gate_and_keeps_committed_roster<br>tests/flows/test_facility_boundaries.gd::test_lodge_hire_no_and_qualification_failure_keep_roster_and_wage<br>tests/flows/test_facility_boundaries.gd::test_lodge_opposite_pub_filter_no_duel_and_nested_cancel |  |
| ACC-M06-SERVICE-C26 | 旅馆港口情报：不收费、不要求空位、只读 | 1 | covered | tests/flows/test_facility_boundaries.gd::test_lodge_port_info_never_charges_or_requires_free_roster<br>tests/flows/test_facility_boundaries.gd::test_lodge_port_info_returns_to_lodge_menu_after_single_confirm |  |
| ACC-M06-SERVICE-C27 | 祈祷：访问内首次R2、幸运封顶100，重复不抽；新访问重置；宗教不符无随机 | 1,2,4 | covered | tests/flows/test_facility_boundaries.gd::test_church_new_visit_resets_prayer_and_wrong_religion_has_no_rng<br>tests/flows/test_facility_commands.gd::test_prayer_first_call_rolls_at_cap_but_repeat_does_not |  |
| ACC-M06-SERVICE-C28 | 捐款：比例≤10（恰好十分之一）先提交幸运再扣钱；零/取消/q11/低于阈值保持精确随机 | 1,2,4 | covered | tests/flows/test_facility_boundaries.gd::test_donation_zero_cancel_q11_and_subthreshold_keep_exact_rng<br>tests/flows/test_facility_commands.gd::test_donate_tenth_equal_threshold_commits_luck_then_money |  |
| ACC-M06-SERVICE-C29 | 捐款金额输入Esc在中文版的取消标志（AB2A→DX:AX）：中文592A/5597只在回车返回、Esc不处理，原版不能取消；现代取消等同输入0回车 | 1,6 | covered | tests/flows/test_facility_boundaries.gd::test_donation_cancel_matches_entering_zero_without_diagnostic |  |
| ACC-M06-SERVICE-C30 | 占卜：付费后伙伴列表取消不退费；拒绝或贫穷不收费；贫穷无确认不退出父层 | 1,3 | covered | tests/flows/test_facility_boundaries.gd::test_fortune_no_confirmation_when_poor_does_not_exit_parent<br>tests/flows/test_facility_boundaries.gd::test_fortune_rejected_or_poor_never_charges<br>tests/flows/test_facility_commands.gd::test_fortune_paid_mates_cancel_keeps_fee |  |
| ACC-M06-SERVICE-C31 | 占卜子结果：事业按字节等级且爵位9读相邻字；爱情取首个合格且仅高好感显示姓名 | 2,6 | covered | tests/flows/test_facility_boundaries.gd::test_fortune_career_byte_level_and_rank9_read_adjacent_word<br>tests/flows/test_facility_boundaries.gd::test_fortune_love_uses_first_eligible_and_only_high_favor_name |  |
| ACC-M06-SERVICE-C32 | 改国籍：保留高位身份、爵位与赠船次数；选否保持一切 | 1,3 | covered | tests/flows/test_facility_boundaries.gd::test_defection_no_keeps_everything<br>tests/flows/test_facility_boundaries.gd::test_defection_preserves_high_identity_rank_and_gift_count |  |
| ACC-M06-SERVICE-C33 | 王宫觐见/商会任务入口：剧情服务未装配时显式诊断不抽随机；装配后由K11处理 | 1,4 | covered | tests/flows/story/test_story_tasks.gd::test_guild_row_snapshot_seed_restore_accept_and_cancel_without_rebuilding_candidates<br>tests/flows/story/test_story_tasks.gd::test_palace_home_country_noncapital_then_personal_veto_blocks_public_report<br>tests/flows/test_facility_commands.gd::test_public_task_entries_are_explicit_unimplemented_without_rng |  |
| ACC-M06-SERVICE-C34 | 王宫MENU37君主菜单（ruler_menu_ready消费者） | 1 | blocked | — | ruler_menu_ready 已由 PalaceMeetRulerFlow.run 消费并分派 MENU55；tests/flows/economy/test_palace_grants.gd::test_meet_ruler_consumes_only_ready_result 验证 ready/no-ready 门，故旧“无消费者”理由失效。该测试未证明原合同 MENU37 君主菜单与现 MENU55 分派的全部选项对应和返回语义；仍需这两接口的明确证据对照及本编号完整断言映射，保留 blocked。 |
| ACC-M06-SERVICE-C35 | 设施版本数值与消息ID、数据族完整校验与读副本隔离、炮装载有符号低字 | 2,6 | covered | tests/unit/test_facility_data.gd::test_cannon_load_oracle_and_signed_low_word<br>tests/unit/test_facility_data.gd::test_full_family_validation_and_read_copy_isolation<br>tests/unit/test_facility_oracle.gd::test_version_bound_numbers_and_message_ids |  |
| ACC-M06-SERVICE-C36 | 设施数据抽取：错误主程序先拒绝、批准价格指针与指令守卫、候选族缺失/宽度错拒绝、中文字节一致 | 6 | covered | tools/tests/test_facilities.py::test_approved_prices_pointer_ids_and_instruction_guard<br>tools/tests/test_facilities.py::test_candidate_family_missing_or_wrong_width_rejected<br>tools/tests/test_facilities.py::test_wrong_main_rejected_before_interpreting_offsets |  |
| ACC-M06-SERVICE-C37 | 当日招募屏蔽存档后保留至日结；访问旗标（祈祷）不入存档 | 3,7 | covered | tests/flows/test_pub_flow.gd::test_daily_recruit_mask_survives_save_but_visit_flags_do_not |  |
| ACC-M06-SERVICE-C38 | 宿主计时器维度 | 5 | not_applicable | — | 设施/经济业务不读取宿主计时器；宿主计时只在K13呈现层（ACC-M13-INPUT/ACC-X-DEVICE）。模拟时间维度由同族其他用例核验。 |
| ACC-M06-SERVICE-C39 | 码头入口的王宫邀请检测：同请客之门再比港口国籍低3位与主角国籍低4位，相同才对白并置B17 | 1,3 | covered | tests/flows/story/test_royal_invitation.gd::test_harbor_entry_invitation_requires_port_nation_match |  |

## ACC-M06-SHIPYARD

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M06-SHIPYARD-C01 | 二手库存缓存：命中零抽；未命中R(localCount)×3再R(sharedCount)×2；单一本地候选仍三抽 | 1,2,4 | covered | tests/unit/test_facility_data.gd::test_stock_single_local_candidate_still_advances_three_dos_draws_and_cache_does_not |  |
| ACC-M06-SHIPYARD-C02 | 报价/材质/换购信用/最低还价公式与u16报价输入截断 | 2 | covered | tests/unit/test_shipyard_rules.gd::test_odd_credit_and_synthetic_out_of_domain_repair_wrap<br>tests/unit/test_shipyard_rules.gd::test_price_material_half_credit_and_unsigned_quote_input |  |
| ACC-M06-SHIPYARD-C03 | 特殊船型22开放6行材质（Steel索引5、耐久参数13），零日订单与二手耐久 | 2,6 | covered | tests/unit/test_shipyard_rules.gd::test_steel_and_zero_day_order |  |
| ACC-M06-SHIPYARD-C04 | 低价拒绝：R5==0驱逐并设当日位2，否则普通拒绝；入口拒绝249 | 1,4 | covered | tests/flows/test_shipyard_flow.gd::test_low_offer_refusal_and_expulsion_have_distinct_results_and_entry_gate |  |
| ACC-M06-SHIPYARD-C05 | 船价数字输入取消恢复原报价（取消值非零亦然），报价函数本身不付款 | 1,3 | covered | tests/flows/test_shipyard_flow.gd::test_price_number_cancel_returns_silently |  |
| ACC-M06-SHIPYARD-C06 | 二手购买议价取消后照常查资金、付款、命名，结果与直接接受一致，不抽R5、不另计时间 | 1,3,4,5 | covered | tests/flows/test_shipyard_purchase.gd::test_used_price_input_cancel_returns_without_paying |  |
| ACC-M06-SHIPYARD-C07 | 新造：材质取消回选，付款后有预填名的命名页取消即沿用默认名放行（DEC-SHIP-NAME-DEFAULT，产品差异），舱容取消仍保留已付待交船，不提前占用空闲船长 | 1,3 | covered | tests/flows/test_shipyard_purchase.gd::test_order_name_back_keeps_type_name_and_capacity_cancel_keeps_paid_pending |  |
| ACC-M06-SHIPYARD-C08 | 新造门：首行FF/工业门251先于377；预留满377；全部逻辑槽满进入换购 | 1,2 | covered | tests/flows/test_shipyard_purchase.gd::test_new_first_ff_and_industry_gate_return_251_without_reservation_or_mutation<br>tests/flows/test_shipyard_purchase.gd::test_new_reserve_full_reports_377_but_all_logical_slots_full_enters_exchange |  |
| ACC-M06-SHIPYARD-C09 | 二手换购保留旧实例，清精确稀疏库存槽；满现役用空闲大副换购 | 1,3 | covered | tests/flows/test_shipyard_purchase.gd::test_used_full_active_fleet_exchanges_with_idle_mate_without_releasing_old_instance<br>tests/flows/test_shipyard_purchase.gd::test_used_trade_keeps_old_instance_and_clears_exact_sparse_stock_slot |  |
| ACC-M06-SHIPYARD-C10 | 二手现金不足239：不改库存、人员和现金 | 1 | covered | tests/flows/test_shipyard_purchase.gd::test_used_page_build_days_follow_new_order_gates |  |
| ACC-M06-SHIPYARD-C11 | 交船：拒绝保留计时；接受时以空闲大副任船长、计时置FF | 1,3 | covered | tests/flows/test_shipyard_purchase.gd::test_delivery_decline_retains_timer_and_accept_uses_idle_first_mate |  |
| ACC-M06-SHIPYARD-C12 | 满舰交船换购：信用、货物与补给转移，按UID释放旧实例（DEC-DEFECTS修复saved-slot缺陷） | 1,3 | covered | tests/flows/test_shipyard_purchase.gd::test_delivery_full_fleet_trade_credit_cargo_and_uid_release |  |
| ACC-M06-SHIPYARD-C13 | 未交付订单存档读档后从读档状态交船，船名保留且不二次收费 | 3,7 | covered | tests/flows/test_shipyard_purchase.gd::test_pending_order_survives_save_then_delivers_from_loaded_state |  |
| ACC-M06-SHIPYARD-C14 | 出售：旗舰替换取消前不改船长；V/2信用、现金封顶600000000、释放实例 | 1,2,3 | covered | tests/flows/test_shipyard_flow.gd::test_flagship_sale_cancels_at_replacement_without_early_captain_change<br>tests/flows/test_shipyard_flow.gd::test_sale_half_credit_cash_cap_and_instance_release |  |
| ACC-M06-SHIPYARD-C15 | 修理：费用20·units（s16），按当前损伤；提交后选船取消保留付款；拒绝/资金不足不改船 | 1,2,3 | covered | tests/flows/test_shipyard_flow.gd::test_repair_commits_then_selection_cancel_keeps_payment_and_restored_ship<br>tests/flows/test_shipyard_flow.gd::test_repair_rejection_and_insufficient_funds_do_not_modify_ship<br>tests/unit/test_shipyard_rules.gd::test_repair_uses_current_damage_not_max_hull_increase |  |
| ACC-M06-SHIPYARD-C16 | 改舱：确认超载返回0不扣费不部分写；炮数取消回船员数输入，全程无写入 | 1,3 | covered | tests/flows/test_shipyard_flow.gd::test_capacity_gun_cancel_goes_back_to_crew_then_preserves_existing_state<br>tests/flows/test_shipyard_flow.gd::test_capacity_overload_rejects_without_fee_or_partial_capacity_write |  |
| ACC-M06-SHIPYARD-C17 | 改造船首像/炮/改名逐项提交，退出改造菜单不回滚 | 1,3 | covered | tests/flows/test_shipyard_flow.gd::test_remodel_figurehead_guns_and_name_commit_across_menu_exit |  |
| ACC-M06-SHIPYARD-C18 | 稀有船首像：Industry、Economy>800且Luck>80才抽R20，0再抽R(Luck)≥90；门外零抽 | 2,4 | covered | tests/unit/test_shipyard_rules.gd::test_rare_figurehead_gate_r20_then_luck_roll_boundaries |  |
| ACC-M06-SHIPYARD-C19 | 稀有炮：两者>900且Luck>90才抽一次R20；种类数min((I+E)//200+1,6) | 2,4 | covered | tests/unit/test_shipyard_rules.gd::test_rare_gun_gate_single_r20_and_count_cap |  |
| ACC-M06-SHIPYARD-C20 | 王室赠船：先建待领船与零日订单再扣次数；命名框预填船型名，取消或空提交即沿用默认名放行（RC-353，DEC-SHIP-NAME-DEFAULT），不二次赠船 | 1,3 | covered | tests/flows/test_facility_boundaries.gd::test_gift_name_back_or_empty_submit_keeps_type_name<br>tests/flows/test_facility_boundaries.gd::test_gift_name_rename_after_default_prompt_without_second_gift_or_payment |  |
| ACC-M06-SHIPYARD-C21 | 王室赠船拒绝：无次数/同港待领461、空间531、船长532，均不预留 | 1,2 | covered | tests/flows/test_facility_boundaries.gd::test_gift_full_active_fleet_rejects_with_531_without_reservation<br>tests/flows/test_facility_boundaries.gd::test_gift_no_captain_same_port_pending_or_no_quota_do_not_allocate |  |
| ACC-M06-SHIPYARD-C22 | 王室赠船等待中读档：464等待先于全部分配与次数写入；获得事件中读档不改新状态 | 1,3 | covered | tests/flows/test_facility_boundaries.gd::test_gift_464_wait_load_precedes_all_allocation_and_quota_writes<br>tests/flows/test_facility_boundaries.gd::test_gift_acquired_event_load_cannot_modify_new_state |  |
| ACC-M06-SHIPYARD-C23 | 寄泊三态：存放清两侧船员保留船体货物；取出可换待领当前船并用首个船长；交换保留现役船长 | 1,3 | covered | tests/flows/test_moor.gd::test_exchange_retains_active_captain_health_but_each_ships_own_goods<br>tests/flows/test_moor.gd::test_restore_can_swap_pending_current_ship_and_uses_first_captain<br>tests/flows/test_moor.gd::test_store_clears_crew_both_sides_and_keeps_body_and_cargo |  |
| ACC-M06-SHIPYARD-C24 | 寄泊取消：父取消仍整理不收费；第二列表取消不交换；各命令首选/确认取消保持；满5泊位先于选择拒存 | 1,2 | covered | tests/flows/test_moor.gd::test_each_moor_command_first_selection_and_confirmation_cancel_keep_state<br>tests/flows/test_moor.gd::test_exchange_second_list_cancel_returns_without_swap<br>tests/flows/test_moor.gd::test_full_five_berths_refuse_store_before_selection<br>tests/flows/test_moor.gd::test_parent_cancel_still_compacts_without_mooring_or_charging |  |
| ACC-M06-SHIPYARD-C25 | 寄泊三命令经交互完整提交且免费 | 1 | covered | tests/flows/test_moor.gd::test_each_moor_command_commits_through_interaction_without_fee |  |
| ACC-M06-SHIPYARD-C26 | 宿主计时器维度 | 5 | not_applicable | — | 设施/经济业务不读取宿主计时器；宿主计时只在K13呈现层（ACC-M13-INPUT/ACC-X-DEVICE）。模拟时间维度由同族其他用例核验。 |

## ACC-M06-TRADE

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M06-TRADE-C01 | 空物品袋、原版20槽及扩展槽选择、重复ID稳定键映射 | 1,2,6 | covered | tests/flows/world/test_item_use_matrix.gd::test_twenty_slot_selector_keeps_slot_values_duplicates_and_last_slot |  |
| ACC-M06-TRADE-C02 | 类别<7佩戴、三组各一件、已装备与拒绝均守字段边界 | 1,2,3 | covered | tests/flows/world/test_item_use_matrix.gd::test_each_category_below_seven_equips_and_unequips_within_its_group<br>tests/flows/world/test_item_use_matrix.gd::test_three_groups_are_exclusive_and_later_cancel_keeps_committed_equipment |  |
| ACC-M06-TRADE-C03 | 类别8只显示原文；未知或其他类别拒绝不写状态 | 1,3,6 | covered | tests/flows/world/test_item_use_matrix.gd::test_other_categories_refuse_equip_and_non_item_actions_without_writes |  |
| ACC-M06-TRADE-C04 | 类别9调用apply_cure后删除第一个同ID槽（成功和失败） | 1,2,3,4 | covered | tests/flows/world/test_item_use_flow.gd::test_two_emergency_items_clear_flags_without_rng<br>tests/flows/world/test_item_use_matrix.gd::test_failed_emergency_items_still_delete_first_slot_and_cancel_does_not_refund |  |
| ACC-M06-TRADE-C05 | 历史重复编号保留：测量/地图占位语义并入C15 | 1,3,4,6 | not_applicable | — | 与C15映射同一测试函数且没有独立断言，合并至C15；本号不再声明独立业务覆盖。 |
| ACC-M06-TRADE-C06 | 海上与海战父流程复用，菜单取消不加行动时间 | 1,4,5 | covered | tests/flows/world/test_item_use_matrix.gd::test_sea_and_battle_parents_reuse_item_flow_without_time_or_action_cost |  |
| ACC-M06-TRADE-C07 | 合法海上边界存档读回佩戴/删除并继续流程 | 3,7 | covered | tests/flows/world/test_item_use_matrix.gd::test_equipment_and_deletion_survive_save_and_flow_continues_on_loaded_state |  |
| ACC-M06-TRADE-C08 | 贸易/投资既有业务其余等价类待后续逐合同展开 | 1,2,3,4,5,6,7 | not_applicable | — | 原“贸易/投资其余等价类”占位已按合同拆分为C23..C49逐项展开，本号保留稳定编号不再承载独立语义。 |
| ACC-M06-TRADE-C09 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M06-TRADE-C10 | 物品类别0..15全分派表、原ID23..28/41..43及扩展同号拒绝 | 1,2,6 | covered | tests/unit/world/test_item_use_rules.gd::test_category_dispatch_and_original_id_effects<br>tests/unit/world/test_item_use_rules.gd::test_refusal_prefixes_are_original_text |  |
| ACC-M06-TRADE-C11 | 怀表tick0/1/2/3/71为0:00/0:20/0:40/1:00/23:40及具名等级边界向量 | 2,6 | covered | tests/unit/world/test_item_use_rules.gd::test_watch_and_grade_use_chinese_integer_formulas |  |
| ACC-M06-TRADE-C12 | 真实EconomyService首同ID删除返回值：重复ID、末槽命中、缺失三向量 | 1,2 | covered | tests/unit/economy/test_remove_carried_item.gd::test_remove_first_carried_item_preserves_other_slots_and_rng |  |
| ACC-M06-TRADE-C13 | 未知类别9物品44选中后重复槽，仍删除第一个同ID槽 | 1,2,3 | covered | tests/flows/world/test_item_use_flow.gd::test_emergency_default_deletes_first_matching_id |  |
| ACC-M06-TRADE-C14 | 毒药/柠檬汁依次清鼠疫/坏血标志并删物品，不取业务随机 | 1,3,4 | covered | tests/flows/world/test_item_use_flow.gd::test_two_emergency_items_clear_flags_without_rng |  |
| ACC-M06-TRADE-C15 | 类别7/8/12完整状态不变，测量/地图占位诊断各一次 | 1,3,4,6 | covered | tests/flows/world/test_item_measure_map.gd::test_fragment_origin_wraps_column_and_keeps_top_row<br>tests/flows/world/test_item_measure_map.gd::test_map_item_emits_fragment_and_waits_without_writes<br>tests/flows/world/test_item_measure_map.gd::test_measure_in_port_only_says_use_on_ship<br>tests/flows/world/test_item_measure_map.gd::test_surveying_hero_reads_quantized_position_without_random<br>tests/flows/world/test_item_measure_map.gd::test_surveying_mate_from_roster_reads_without_error<br>tests/flows/world/test_item_measure_map.gd::test_wrong_mate_then_cancel_falls_back_to_hero_guess_with_r100<br>tests/flows/world/test_item_use_flow.gd::test_aids_preserve_state |  |
| ACC-M06-TRADE-C16 | 七类别装备三组重建，保留未知位、非随身装备和原槽序 | 2,3 | covered | tests/flows/world/test_item_use_flow.gd::test_equipment_rebuilds_three_groups_and_clears_invalid_equipped_type |  |
| ACC-M06-TRADE-C17 | 取下只清目标装备，类别7佩戴拒绝且完整状态不变 | 1,3 | covered | tests/flows/world/test_item_use_flow.gd::test_unequip_and_rejected_equipment |  |
| ACC-M06-TRADE-C18 | 海上物品取消回父菜单不加日历成本，空袋海上/海战入口禁用 | 1,3,5 | covered | tests/flows/world/test_item_use_flow.gd::test_sea_entry_and_empty_item_gates |  |
| ACC-M06-TRADE-C19 | 真实物品删除写入边界：完整状态含RNG种子除目标物品槽外保持一致 | 3,4 | covered | tests/unit/economy/test_remove_carried_item.gd::test_remove_first_carried_item_preserves_other_slots_and_rng |  |
| ACC-M06-TRADE-C20 | 重复装备ID只首次读装备位，选另一组保留最后不同ID；选择器保留重复槽 | 1,2,3,4 | covered | tests/flows/world/test_item_use_boundaries.gd::test_duplicate_equipment_id_does_not_override_last_distinct_item |  |
| ACC-M06-TRADE-C21 | 类别8的ID23..43逐项脚本：23..28文本分派，其余拒绝且完整状态与业务随机不变 | 1,2,3,4,6 | covered | tests/flows/world/test_item_use_boundaries.gd::test_all_aid_ids_and_defaults_preserve_state_without_business_rng |  |
| ACC-M06-TRADE-C22 | 类别9具名14个原ID向量仅删首槽；42仅一次R6且10天，其余零业务随机 | 1,2,3,4,6 | covered | tests/flows/world/test_item_use_boundaries.gd::test_all_emergency_ids_and_defaults_delete_once |  |
| ACC-M06-TRADE-C23 | 买卖正常提交，已提交买入在后续取消后保留 | 1,3 | covered | tests/flows/economy/test_market.gd::test_buy_sell_normal_and_committed_purchase_survives_cancel |  |
| ACC-M06-TRADE-C24 | 买入各取消点（外层/报价/选船/数量/零报价/零数量）不改现金、货物、行情和日历 | 1,3,5 | covered | tests/flows/economy/test_market.gd::test_all_buy_cancel_points_preserve_money_cargo_rates |  |
| ACC-M06-TRADE-C25 | 无钱/无舱位/无空槽在选择前拒绝；买后预检退出；同货满槽仍不通过空槽预检 | 1,2 | covered | tests/flows/economy/test_market.gd::test_full_same_goods_slots_still_fail_empty_slot_precheck<br>tests/flows/economy/test_market.gd::test_no_money_and_full_hold_reject_before_selection<br>tests/flows/economy/test_market.gd::test_post_purchase_precheck_exits_when_no_cash_or_no_room |  |
| ACC-M06-TRADE-C26 | 现金<价/2预检与数量0界 | 2 | covered | tests/flows/economy/test_market.gd::test_half_price_precheck_and_zero_quantity_bound |  |
| ACC-M06-TRADE-C27 | 不合格船静默重选；待交付船不参与买卖；无船直接返回 | 1 | covered | tests/flows/economy/test_market.gd::test_ineligible_ship_silently_repeats_ship_selector<br>tests/flows/economy/test_market.gd::test_no_ships_returns_without_any_prompt<br>tests/flows/economy/test_market.gd::test_pending_ship_is_excluded_from_cargo_and_trade |  |
| ACC-M06-TRADE-C28 | 卖出取消与零数量（零数量仍走原更新链） | 1,2 | covered | tests/flows/economy/test_market.gd::test_sell_cancel_and_zero_quantity |  |
| ACC-M06-TRADE-C29 | 议价：无技能低于T重复后按阈值接受；会计仅交涉技能时第二次低报价成功 | 1,2 | covered | tests/flows/economy/test_market.gd::test_bargain_without_skill_repeats_then_accepts_threshold<br>tests/flows/economy/test_market.gd::test_bookkeeper_negotiation_applies_on_second_low_offer |  |
| ACC-M06-TRADE-C30 | 许可证/无控制者/特产阈值；特产提示先阈值后行情，消息参数按原顺序含货名 | 1,6 | covered | tests/flows/economy/test_market.gd::test_permit_and_no_controller_and_specialty_threshold<br>tests/flows/economy/test_market.gd::test_specialty_hint_prioritizes_threshold_then_rate<br>tests/flows/economy/test_market.gd::test_specialty_messages_include_goods_name_in_original_parameter_order |  |
| ACC-M06-TRADE-C31 | 价格宽度：(rate+50)·s16(base)/100、税率低16位、卖出重报价；现金回绕与部分装载 | 2 | covered | tests/flows/economy/test_market.gd::test_money_wrap_and_cargo_partial_load<br>tests/unit/economy/test_trade_rules.gd::test_buy_low_word_and_sell_requote<br>tests/unit/economy/test_trade_rules.gd::test_price_width_and_specialty |  |
| ACC-M06-TRADE-C32 | 无特产与零货物为真实条目；零报价不杜撰不可用消息；确认参数先货物ID后价格 | 2,6 | covered | tests/flows/economy/test_market.gd::test_absent_specialty_and_zero_cargo_are_real_entries<br>tests/flows/economy/test_market.gd::test_buy_confirmation_passes_goods_id_before_price<br>tests/flows/economy/test_market.gd::test_zero_offer_has_no_invented_unavailable_message |  |
| ACC-M06-TRADE-C33 | 货槽与补给分离、补给除法、空ID；月行情按港口与类别顺序抽R5并处理跨50 | 2,4 | covered | tests/unit/economy/test_trade_rules.gd::test_cargo_separate_supply_division_and_empty_id<br>tests/unit/economy/test_trade_rules.gd::test_monthly_order_and_crossing_fifty |  |
| ACC-M06-TRADE-C34 | 买入后存档，读档续卖与连续执行结果一致，交易不推进日历 | 3,5,7 | covered | tests/flows/economy/test_market.gd::test_purchase_survives_save_and_sale_continues_on_loaded_state_without_time |  |
| ACC-M06-TRADE-C35 | 商业投资：累计≥50000拒、上限min(cash,50000-累计)、超限整笔拒绝不部分提交 | 1,2 | covered | tests/flows/economy/test_market_invest_rate.gd::test_commerce_investment_limit_and_no_partial_rejection |  |
| ACC-M06-TRADE-C36 | 投资提交：累计、支持度、控制者、奖励与关系按版本写序；已是本国控制无二次奖励 | 1,3 | covered | tests/flows/economy/test_market_invest_rate.gd::test_existing_home_control_gives_no_second_capture_reward<br>tests/flows/economy/test_market_invest_rate.gd::test_investment_commits_control_reward_relations_and_order |  |
| ACC-M06-TRADE-C37 | 投资取消/零→13，1..499/500..9999/≥10000分别14/15/16 | 1,2,6 | covered | tests/flows/economy/test_market_invest_rate.gd::test_market_invest_cancel_zero_and_positive_message |  |
| ACC-M06-TRADE-C38 | 取消投资与首都拒绝不提交；世界写入器拒绝时诊断 | 1,3 | covered | tests/flows/economy/test_market_invest_rate.gd::test_cancelled_investment_and_refusal_never_commit<br>tests/flows/economy/test_market_invest_rate.gd::test_rejected_world_investment_commit_is_diagnosed |  |
| ACC-M06-TRADE-C39 | 投资等待中替换会话：工业不提交旧输入；商业保留已提交状态 | 1,3 | covered | tests/flows/economy/test_market_invest_rate.gd::test_commerce_wait_owner_replacement_preserves_committed_state<br>tests/flows/economy/test_market_invest_rate.gd::test_industry_wait_owner_replacement_never_commits_stale_input |  |
| ACC-M06-TRADE-C40 | 船厂工业投资：先支持度/控制者后扣现金；取消或不可用不写 | 1,3 | covered | tests/flows/test_shipyard_flow.gd::test_industry_investment_commits_support_and_cancel_or_unavailable_does_not_write |  |
| ACC-M06-TRADE-C41 | 支持度增益：海盗只减不增，其他非零份额均减后按国家ID升序去余数 | 2 | covered | tests/unit/test_facility_rules.gd::test_investment_support_redistributes_remainder_in_country_order |  |
| ACC-M06-TRADE-C42 | 月末发展min(1000,old+accum//300)并清空两项累计（含余数） | 2,3 | covered | tests/flows/test_nation_service.gd::test_monthly_ports_discard_remainder_bank_floor_and_old_season_permits |  |
| ACC-M06-TRADE-C43 | 行情：列出未售商品不写状态；五行分页后回类别，无额外等待 | 1,6 | covered | tests/flows/economy/test_market_invest_rate.gd::test_market_rate_draws_eight_per_screen_then_returns_to_category_without_extra_wait<br>tests/flows/economy/test_market_invest_rate.gd::test_market_rate_lists_unsold_goods_without_writing_state |  |
| ACC-M06-TRADE-C44 | 投资/行情的中文命令入口锚点与类别名文案 | 6 | blocked | — | 投资半已核：中文2A2B6（商业）/31AD0（工业）按原字节核对，MESSAGE2/7/8/13..16分支已接（test_market_invest_rate、test_shipyard_flow）。行情半待做：中文2A4CF/2A3A2为MESSAGE151加整类两栏一屏、无翻页等待，需改文本键，转线3。 |
| ACC-M06-TRADE-C45 | 货池：提取保留零货、只丢补给余数；数量为新总量，匹配项优先于空槽；满池无匹配拒转 | 2,3 | covered | tests/unit/test_ship_cargo_pool.gd::test_extract_preserves_zero_goods_and_drops_only_supply_remainders<br>tests/unit/test_ship_cargo_pool.gd::test_full_pool_no_matching_type_refuses_transfer<br>tests/unit/test_ship_cargo_pool.gd::test_quantity_is_new_total_and_matching_pool_item_wins_before_empty_slot |  |
| ACC-M06-TRADE-C46 | 道具店买：空钱/满袋/同ID低类别/确认否不提交；成功写首空槽不减库存；确认后才查价格 | 1,2,3 | covered | tests/flows/test_facility_boundaries.gd::test_shop_buy_empty_money_full_bag_and_confirmation_no_never_commit<br>tests/flows/test_facility_boundaries.gd::test_shop_insufficient_price_is_checked_after_confirmation<br>tests/flows/test_facility_commands.gd::test_shop_buy_keeps_stock_and_uses_first_empty_slot |  |
| ACC-M06-TRADE-C47 | 道具店卖：中文零价可确认并删首个同ID；拒绝还价恰一次R100、Luck等号成功、第二次否保留；空袋/已装备/零评价不报价 | 1,2,4,6 | covered | tests/flows/test_facility_boundaries.gd::test_shop_reject_counter_exact_luck_and_second_no_preserve_item_and_rng<br>tests/flows/test_facility_boundaries.gd::test_shop_sell_empty_bag_equipped_and_zero_rating_never_quote_or_commit<br>tests/flows/test_facility_commands.gd::test_shop_zero_sale_is_confirmable_and_first_duplicate_is_removed |  |
| ACC-M06-TRADE-C48 | 道具店秘密品时段（tick 6..11）与类别7重复ID边界 | 2,5 | covered | tests/flows/test_facility_boundaries.gd::test_shop_secret_hours_and_duplicate_category_seven_boundary |  |
| ACC-M06-TRADE-C49 | 宿主计时器维度 | 5 | not_applicable | — | 设施/经济业务不读取宿主计时器；宿主计时只在K13呈现层（ACC-M13-INPUT/ACC-X-DEVICE）。模拟时间维度由同族其他用例核验。 |

## ACC-M07-CONDITION

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M07-CONDITION-C01 | 比例箭头：选中<100加1，次项>0减1否则第三项；减少加到次项；显示floor分配余数归第三组 | 1,2 | covered | tests/flows/test_fleet_condition.gd::test_ratio_panel_and_ship_list_show_counts<br>tests/unit/fleet/test_condition_contracts.gd::test_ratio_arrow_rotation_limits_and_display_remainder<br>tests/unit/test_crew_supply.gd::test_ratio_arrows_preserve_sum_and_rounding_remainder |  |
| ACC-M07-CONDITION-C02 | 比例每次箭头立即写入，退出保留 | 1,3 | covered | tests/flows/test_fleet_condition.gd::test_arrow_cancel_keeps_prior_change |  |
| ACC-M07-CONDITION-C03 | 招募数量：E=魅力/3，available=min(E*经济/500,(爵位+1)*E)，单价经济/20+5，最大受空铺位与资金限制 | 2 | covered | tests/flows/test_pub_flow.gd::test_recruit_foreign_port_uses_hero_rank_and_pool_messages |  |
| ACC-M07-CONDITION-C04 | 招募拒绝：无铺位29、资金<10为30；数量0或取消不购买、不置日标志、不取随机 | 1,4 | covered | tests/flows/test_pub_flow.gd::test_recruit_full_or_cash_below_ten_rejects_without_input_or_random<br>tests/flows/test_pub_flow.gd::test_recruit_input_cancel_preserves_daily_flag_money_and_crew |  |
| ACC-M07-CONDITION-C05 | 招募退款与混合健康：池=池+旧-新，退款min(N,池)*单价，新增船员健康60加权，全额退款仍置日标志 | 1,2,3 | covered | tests/flows/test_pub_flow.gd::test_dismiss_cancel_input_retains_previous_ship_change<br>tests/flows/test_pub_flow.gd::test_recruit_full_refund_still_sets_daily_flag_and_does_not_reset_visit_mood |  |
| ACC-M07-CONDITION-C06 | 改派健康加权：增加取池健康、减少回池加权，空船/空池健康0 | 2,3 | covered | tests/unit/test_crew_supply.gd::test_reassign_health_uses_pool_and_commits_each_step |  |
| ACC-M07-CONDITION-C07 | 改派数字取消不写、退出有剩余池需确认，拒绝继续 | 1,3 | covered | tests/flows/test_fleet_condition.gd::test_number_cancel_keeps_previous_health_and_remaining_pool_requires_confirmation |  |
| ACC-M07-CONDITION-C08 | 每日消耗min(库存, floor(crew*ration/(100或登陆200))+1)，零船员仍消耗 | 2 | covered | tests/flows/test_fleet_condition.gd::test_daily_periodic_adapter_skips_port_then_consumes_once_at_sea<br>tests/unit/fleet/test_condition_contracts.gd::test_daily_consumption_and_health_change_vectors<br>tests/unit/test_crew_supply.gd::test_supply_own_stock_does_not_top_up_and_zero_crew_still_consumes |  |
| ACC-M07-CONDITION-C09 | 健康变化t=100-领导/5-ration，正值/5、非正/10，钳0..100 | 2 | covered | tests/unit/fleet/test_condition_contracts.gd::test_daily_consumption_and_health_change_vectors |  |
| ACC-M07-CONDITION-C10 | 低健康损失IMUL低16/CWD/IDIV再无符号min（donor-width-cases五向量） | 2 | covered | tests/unit/test_crew_supply.gd::test_frozen_cross_ship_loss_width_cases |  |
| ACC-M07-CONDITION-C11 | 跨船供给：取最低活动有库存船，供给船健康/船长与接收船人数交叉使用 | 2,3 | covered | tests/unit/test_crew_supply.gd::test_donor_health_and_receiver_loss_are_distinct |  |
| ACC-M07-CONDITION-C12 | 全舰无库存：健康减min(H,16)，减后<20才计损失 | 1,2 | covered | tests/unit/test_crew_supply.gd::test_no_resource_applies_loss_only_below_twenty_after_reduction |  |
| ACC-M07-CONDITION-C13 | 先食物后饮水，疾病钩子在两遍之后执行一次 | 3,4 | covered | tests/flows/test_fleet_condition.gd::test_world_disease_hook_runs_once_after_food_water |  |
| ACC-M07-CONDITION-C14 | 全空结束：无活动船577、有船无人442，结束状态0x19 | 1,2 | covered | tests/flows/test_fleet_condition.gd::test_empty_crew_returns_game_over_after_supply_passes<br>tests/unit/fleet/test_condition_contracts.gd::test_crew_empty_end_distinguishes_no_active_ship_and_no_crew |  |
| ACC-M07-CONDITION-C15 | 补给购买：价格低16位有符号截断、最大量受空舱与资金限制、0/取消不写、倾倒不付款 | 1,2 | covered | tests/flows/test_harbor.gd::test_supply_commit_cancel_dump_and_live_inherited_price<br>tests/flows/test_harbor.gd::test_supply_number_cancel_and_no_money_are_read_only<br>tests/flows/test_harbor.gd::test_supply_price_keeps_low_word_signed_division<br>tests/flows/test_harbor.gd::test_supply_writer_rejects_over_capacity_without_touching_inventory |  |
| ACC-M07-CONDITION-C16 | 出航预计天数：水/粮/人数u16合计，min/总人数，消息59/60/61/58分段；拒绝不出航 | 1,2 | covered | tests/flows/test_harbor.gd::test_departure_accumulator_boundary_and_confirmed_commit<br>tests/flows/test_harbor.gd::test_departure_decline_and_zero_supplies_leave_state<br>tests/unit/fleet/test_condition_contracts.gd::test_sail_guard_projected_days_use_u16_totals_and_message_bands |  |
| ACC-M07-CONDITION-C17 | 出航航海员判定：每船floor(crew*N/100)>0，否则57 | 1,2 | blocked | — | 研究冲突：MOD07 sail-guard写floor(crew*N/100)，而harbor_rules.gd注明PORT-DEPART-GATE继承Windows三累加器且“DOS同等链尚未独立补证”；需主导裁定采用哪一合同。 |
| ACC-M07-CONDITION-C18 | 修理：单位=最大-当前-转向-推进+基准转向+基准推进，费用20*单位；0单位204、拒绝206、钱不足207 | 1,2 | covered | tests/flows/test_shipyard_flow.gd::test_repair_commits_then_selection_cancel_keeps_payment_and_restored_ship<br>tests/flows/test_shipyard_flow.gd::test_repair_rejection_and_insufficient_funds_do_not_modify_ship<br>tests/unit/test_shipyard_rules.gd::test_repair_uses_current_damage_not_max_hull_increase |  |
| ACC-M07-CONDITION-C19 | 改舱：货舱=型号容量-铺位-炮位，超载拒绝，两级输入取消回退，提交后才收费 | 1,2,3 | covered | tests/flows/test_shipyard_flow.gd::test_capacity_gun_cancel_goes_back_to_crew_then_preserves_existing_state<br>tests/flows/test_shipyard_flow.gd::test_capacity_overload_rejects_without_fee_or_partial_capacity_write |  |
| ACC-M07-CONDITION-C20 | 炮与船首像：同型累加、异型替换、船首像500*n*n，取消/拒绝/不足不写不收费 | 1,2 | covered | tests/flows/test_fleet.gd::test_equipment_flow_price_then_cancel_preserves_paid_cannons<br>tests/flows/test_fleet.gd::test_uid_creation_release_and_cannon_mapping<br>tests/flows/test_shipyard_flow.gd::test_remodel_figurehead_guns_and_name_commit_across_menu_exit |  |
| ACC-M07-CONDITION-C21 | 忠诚消费者：港口离队劝阻门与顺序委托MOD07-A:harbor-departure | 1,4 | covered | tests/flows/fleet/test_harbor_departure.gd::test_loyalty_threshold_29_rolls_30_does_not<br>tests/flows/fleet/test_harbor_departure.gd::test_night_actor_r3_precedes_departure_roll_and_day_skips_it<br>tests/flows/fleet/test_harbor_departure.gd::test_no_candidates_draws_nothing_and_hero_captain_and_captains_excluded<br>tests/flows/fleet/test_harbor_departure.gd::test_personality_low_bits_select_bound_in_roster_order |  |
| ACC-M07-CONDITION-C22 | 健康显示加权floor(Σcrew*H/max(Σcrew,1))，零船员显示0 | 2 | covered | tests/unit/test_crew_supply.gd::test_supply_own_stock_does_not_top_up_and_zero_crew_still_consumes<br>tests/unit/test_fleet_summary.gd::test_independent_summary_vectors_and_chinese_gun_tables |  |
| ACC-M07-CONDITION-C23 | 疾病施效（鼠害-10粮、坏血病R2与知识损失）及未装配世界服务时只诊断不施效 | 1,4 | covered | tests/flows/test_fleet_condition.gd::test_depletion_reports_transition_and_unwired_world_does_not_apply_existing_disease<br>tests/flows/test_fleet_condition.gd::test_scurvy_missing_captain_still_consumes_active_ship_random<br>tests/flows/test_fleet_condition.gd::test_world_disease_hook_runs_once_after_food_water<br>tests/unit/test_crew_supply.gd::test_diseases_do_not_generate_occurrence_and_zero_crew_consumes_rng |  |
| ACC-M07-CONDITION-C24 | 耗尽提示：本日新耗尽才报146/147/148，次日已空不重复 | 1,5 | covered | tests/flows/test_fleet_condition.gd::test_depletion_reports_transition_and_unwired_world_does_not_apply_existing_disease |  |
| ACC-M07-CONDITION-C25 | 一种早已耗尽、今日另一种刚耗尽时的提示真值表 | 1,6 | blocked | — | 研究未发布该组合真值表（fleet_service.gd TODO(needs-research)；合同只列MESSAGE2:146..148）。 |
| ACC-M07-CONDITION-C26 | 港内跳过、海上每日一次；疾病回调读档或换日历后不继续旧状态 | 5,7 | covered | tests/flows/test_fleet_condition.gd::test_daily_periodic_adapter_skips_port_then_consumes_once_at_sea<br>tests/flows/test_fleet_condition.gd::test_disease_callback_adopts_new_state_without_old_empty_crew_message<br>tests/flows/test_fleet_condition.gd::test_disease_callback_replaces_clock_without_continuing_old_end_check |  |
| ACC-M07-CONDITION-C27 | 装炮未装配经济服务只诊断并取消，存储炮型域外不写 | 1,2 | covered | tests/unit/fleet/test_condition_contracts.gd::test_equipment_without_economy_or_out_of_domain_type_writes_nothing |  |
| ACC-M07-CONDITION-C28 | 船员、健康、比例、库存经合法存档往返后次日消耗结果一致 | 3,7 | covered | tests/unit/fleet/test_condition_contracts.gd::test_condition_fields_roundtrip_and_next_day_matches_unsaved_state |  |
| ACC-M07-CONDITION-C29 | 食水消耗、招募、修理不消费业务随机 | 4 | covered | tests/flows/test_fleet_condition.gd::test_depletion_reports_transition_and_unwired_world_does_not_apply_existing_disease<br>tests/flows/test_pub_flow.gd::test_recruit_full_or_cash_below_ten_rejects_without_input_or_random |  |
| ACC-M07-CONDITION-C30 | MESSAGE1/2提示（29..33、57..61、146..148、204..207、442、577等）中文原文绑定 | 6 | blocked | — | K15文案装配未做（#152 二、表现层）；现只能核对占位编号。 |
| ACC-M07-CONDITION-C31 | 不新增独立疲劳字段 | 3 | not_applicable | — | 合同明确未发现独立疲劳状态，模型无此字段，无可测行为。 |

## ACC-M07-PEOPLE

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M07-PEOPLE-C01 | 年结遍历全部人物（含非玩家、未雇用、扩展人物）且只加年龄 | 1,3 | covered | tests/flows/fleet/test_persons_yearly.gd::test_yearly_callback_changes_only_ages_without_events<br>tests/flows/fleet/test_persons_yearly.gd::test_yearly_step_ages_every_person_and_preserves_rng |  |
| ACC-M07-PEOPLE-C02 | 年龄BYTE边界0→1、254→255、255→0，无筛选 | 2,3 | covered | tests/unit/fleet/test_people_contracts.gd::test_age_byte_boundaries_zero_254_and_255 |  |
| ACC-M07-PEOPLE-C03 | 年结人物无随机、无事件、名册身份不变 | 3,4 | covered | tests/flows/fleet/test_persons_yearly.gd::test_yearly_callback_changes_only_ages_without_events |  |
| ACC-M07-PEOPLE-C04 | 退休年先人物与酒馆递增再GAME_OVER(0x10) | 1,3,5 | covered | tests/flows/fleet/test_persons_yearly.gd::test_retirement_ages_people_and_pub_before_game_over |  |
| ACC-M07-PEOPLE-C05 | 人物面板按研究字段显示含原始BYTE，不钳100 | 2,6 | covered | tests/unit/fleet/test_people_contracts.gd::test_person_info_shows_all_seven_abilities_and_levels_as_raw_bytes |  |
| ACC-M07-PEOPLE-C06 | 招募30人边界、拒绝与资格前置，不套敌港四门 | 1,2,3,4 | covered | tests/unit/fleet/test_people_contracts.gd::test_hire_precheck_order_49_then_140_then_141_and_lodge_skips_loyalty<br>tests/unit/fleet/test_people_contracts.gd::test_hire_score_earliest_best_seven_and_signed_rank_term<br>tests/unit/test_growth_wages.gd::test_hire_precheck_rejects_without_rng_and_ties_choose_first |  |
| ACC-M07-PEOPLE-C07 | 工资先有符号商再u16最小值、按名册顺序月结及欠薪 | 2,3,4 | covered | tests/flows/test_fleet_condition.gd::test_payroll_insufficient_is_not_partial_payment<br>tests/unit/fleet/test_people_contracts.gd::test_wage_quote_vectors_signed_quotient_then_unsigned_min<br>tests/unit/test_growth_wages.gd::test_payroll_counts_duplicate_slots_and_keeps_arrears<br>tests/unit/test_growth_wages.gd::test_quote_uses_unsigned_min_after_signed_division |  |
| ACC-M07-PEOPLE-C08 | 成长逐能力边界与封顶仍消费原随机，等级与经验阶段 | 2,3,4 | covered | tests/unit/test_growth_wages.gd::test_capped_attributes_still_consume_ordered_rng<br>tests/unit/test_growth_wages.gd::test_frozen_growth_boundaries_and_draw_counts |  |
| ACC-M07-PEOPLE-C09 | 岗位交换、船长紧缩、离队与重复项首匹配身份保持 | 1,3 | covered | tests/flows/test_fleet.gd::test_posts_swap_captains_and_compaction_keep_uids<br>tests/flows/test_fleet.gd::test_roster_capacity_commit_and_first_duplicate_dismiss |  |
| ACC-M07-PEOPLE-C10 | 年结完成的合法存档边界读回年龄，继续不重复执行 | 5,7 | covered | tests/flows/fleet/test_people_flows.gd::test_yearly_roster_wages_and_arrears_survive_store_roundtrip_then_continue_once |  |
| ACC-M07-PEOPLE-C11 | 空人物集合年结不新增记录 | 1,2,3 | covered | tests/unit/fleet/test_person_aging_rules.gd::test_yearly_accepts_empty_collection |  |
| ACC-M07-PEOPLE-C12 | 年龄10→11和255→0两个独立BYTE向量 | 2 | covered | tests/unit/fleet/test_person_aging_rules.gd::test_yearly_increments_and_wraps_every_record |  |
| ACC-M07-PEOPLE-C13 | 人物信息名册返回主角及未分配伙伴并保持槽序，查询零写入 | 1,3 | covered | tests/unit/fleet/test_information_queries.gd::test_information_people_include_unassigned_roster_and_preserve_order |  |
| ACC-M07-PEOPLE-C14 | 人物信息年龄255、经验65535保留原值；七能力，显示WORD为-1 | 2,3,6 | covered | tests/unit/fleet/test_information_queries.gd::test_person_info_keeps_source_width_and_excludes_luck_row |  |
| ACC-M07-PEOPLE-C15 | 人物记录布局DS:143A+42*ID与DAT偏移不按原内存复制 | 6 | not_applicable | — | 原记录地址/步长属于版本绑定的证据，不是现代实现要求（docs/architecture/README.md 实现原则）。 |
| ACC-M07-PEOPLE-C16 | 名册FF为空、按槽序列出、不去重、空槽残留工资不计 | 1,2,3 | covered | tests/unit/fleet/test_people_contracts.gd::test_roster_order_no_dedup_and_empty_slot_wage_ignored<br>tests/unit/test_growth_wages.gd::test_payroll_counts_duplicate_slots_and_keeps_arrears |  |
| ACC-M07-PEOPLE-C17 | 岗位缓存按名册升序扫描，畸形重复岗位最后匹配者胜 | 2,3 | covered | tests/unit/fleet/test_people_contracts.gd::test_officer_lookup_last_matching_roster_slot_wins |  |
| ACC-M07-PEOPLE-C18 | 任官：duty2拒绝先于任何写入，旧任者改6，候选原岗位缓存清空，同人同岗允许 | 1,3 | covered | tests/unit/fleet/test_people_contracts.gd::test_job_assignment_refuses_captain_and_moves_old_holders_to_unassigned |  |
| ACC-M07-PEOPLE-C19 | 岗位菜单内层取消不写、外层取消关闭、空名册不进入人物选择 | 1,3 | covered | tests/flows/fleet/test_people_flows.gd::test_job_menu_inner_cancel_writes_nothing_and_empty_roster_offers_no_person<br>tests/flows/test_fleet.gd::test_post_flow_cancel_inner_and_commit_officer |  |
| ACC-M07-PEOPLE-C20 | 船长交换后备：替补非duty1改2、旧船长非duty1改6；只匹配活动船，非活动船旧字段不清理 | 1,3 | covered | tests/flows/test_fleet.gd::test_posts_swap_captains_and_compaction_keep_uids<br>tests/unit/fleet/test_people_contracts.gd::test_captain_swap_fallback_demotes_old_and_keeps_admiral_duty |  |
| ACC-M07-PEOPLE-C21 | 船长菜单退出需主角指挥活动船，否则提示并留在菜单；内层取消不写 | 1,3 | covered | tests/flows/fleet/test_people_flows.gd::test_captain_menu_exit_requires_hero_commanding_active_ship |  |
| ACC-M07-PEOPLE-C22 | 自动船长候选：主角未出现在全部船长字段（含非活动）时居首，其后名册duty>2按槽序 | 1,2,3 | covered | tests/unit/fleet/test_people_contracts.gd::test_auto_captain_list_hero_suppressed_by_inactive_captain_then_roster_duty_over_two |  |
| ACC-M07-PEOPLE-C23 | 普通雇佣预检：非零岗位49、无空位140、酒馆忠诚<=30为141、旅馆跳过忠诚，失败不取随机 | 1,2,4 | covered | tests/flows/test_facility_boundaries.gd::test_lodge_full_roster_rejects_before_random<br>tests/flows/test_facility_boundaries.gd::test_lodge_hire_ignores_pub_loyalty_gate_and_keeps_committed_roster<br>tests/unit/fleet/test_people_contracts.gd::test_hire_precheck_order_49_then_140_then_141_and_lodge_skips_loyalty<br>tests/unit/test_growth_wages.gd::test_hire_precheck_rejects_without_rng_and_ties_choose_first |  |
| ACC-M07-PEOPLE-C24 | 资格分：前七能力最大且并列取先，T=P+trunc(s16(P*rank)/10)，u16(C+R20)<T；通过后才抽R3 | 2,4 | covered | tests/flows/test_pub_flow.gd::test_pub_hire_accepts_or_declines_then_returns_to_correct_menu<br>tests/unit/fleet/test_people_contracts.gd::test_hire_score_earliest_best_seven_and_signed_rank_term |  |
| ACC-M07-PEOPLE-C25 | 雇佣提交：港口FF、舰队=主角舰队、duty6、忠诚min100(+10)、首个空位写ID与报价/10；拒绝报价不写 | 1,2,3 | covered | tests/flows/test_facility_boundaries.gd::test_lodge_hire_ignores_pub_loyalty_gate_and_keeps_committed_roster<br>tests/flows/test_facility_boundaries.gd::test_lodge_hire_no_and_qualification_failure_keep_roster_and_wage<br>tests/flows/test_fleet.gd::test_roster_capacity_commit_and_first_duplicate_dismiss<br>tests/flows/test_pub_flow.gd::test_pub_hire_accepts_or_declines_then_returns_to_correct_menu<br>tests/unit/fleet/test_people_contracts.gd::test_hire_commit_writes_fields_and_caps_loyalty_at_100 |  |
| ACC-M07-PEOPLE-C26 | 岗位菜单227/228/229提示与原文本绑定 | 1,6 | blocked | — | 合同只给出MESSAGE编号；229之后是回岗位菜单还是关闭未写明（exports/people-fleet/dos-v1/documents/mod07-people.md），且K15文案装配未做（#152 二、表现层）。 |
| ACC-M07-PEOPLE-C27 | 解雇：移除首个匹配槽并清工资；无匹配仍写duty0、舰队FF、港口=当前港；不清船、不改忠诚 | 1,3 | covered | tests/flows/test_fleet.gd::test_roster_capacity_commit_and_first_duplicate_dismiss<br>tests/unit/fleet/test_people_contracts.gd::test_dismiss_without_roster_entry_still_writes_person_fields |  |
| ACC-M07-PEOPLE-C28 | 战斗低忠诚船长离队：移除全部匹配槽（工资不清）、共同移除船只、duty0、舰队FF、港口=R54+3 | 1,3,4 | covered | tests/flows/fleet/test_people_flows.gd::test_battle_low_loyalty_captain_leaves_all_roster_slots_and_relocates |  |
| ACC-M07-PEOPLE-C29 | 月结：工资u32求和×10，资金足额才扣，不足置欠薪位；忠诚按八能力最大值、两端钳位、100跳过 | 1,2,3 | covered | tests/flows/test_fleet_condition.gd::test_payroll_insufficient_is_not_partial_payment<br>tests/unit/fleet/test_people_contracts.gd::test_payroll_loyalty_uses_all_eight_attributes_and_clamps_both_ends<br>tests/unit/test_growth_wages.gd::test_payroll_counts_duplicate_slots_and_keeps_arrears |  |
| ACC-M07-PEOPLE-C30 | 月结提示572/574只在总额非0、海上、异常低4位为0时出现；未装配经济服务只诊断一次且不写 | 1,5,6 | covered | tests/flows/fleet/test_people_flows.gd::test_payroll_message_only_at_sea_without_anomaly_and_nonzero_total<br>tests/flows/fleet/test_people_flows.gd::test_payroll_without_economy_service_warns_once_and_writes_nothing |  |
| ACC-M07-PEOPLE-C31 | 港口离队劝阻：候选列表、忠诚<30、R(4-(性格&3))、工资<19、两次确认与解雇 | 1,2,3,4 | covered | tests/flows/fleet/test_harbor_departure.gd::test_duplicate_roster_slots_are_asked_again_after_dismissal<br>tests/flows/fleet/test_harbor_departure.gd::test_first_refusal_dismisses_without_raise_prompt<br>tests/flows/fleet/test_harbor_departure.gd::test_harbor_facility_runs_departure_before_menu<br>tests/flows/fleet/test_harbor_departure.gd::test_hero_without_ship_is_first_candidate_and_only_rolls<br>tests/flows/fleet/test_harbor_departure.gd::test_loyalty_threshold_29_rolls_30_does_not<br>tests/flows/fleet/test_harbor_departure.gd::test_no_candidates_draws_nothing_and_hero_captain_and_captains_excluded<br>tests/flows/fleet/test_harbor_departure.gd::test_personality_low_bits_select_bound_in_roster_order<br>tests/flows/fleet/test_harbor_departure.gd::test_second_refusal_dismisses_and_keeps_old_wage_out_of_roster<br>tests/flows/fleet/test_harbor_departure.gd::test_spokesman_order_and_fallback<br>tests/flows/fleet/test_harbor_departure.gd::test_supply_port_skips_whole_prefix<br>tests/flows/fleet/test_harbor_departure.gd::test_wage_18_asks_and_both_yes_raise_one_step_and_set_loyalty_30 |  |
| ACC-M07-PEOPLE-C32 | 普通人物列表准入：排除主角，要求bit20与同处（同港、玩家舰队、停靠本港的舰队），酒馆另需bit10 | 1,3 | covered | tests/flows/fleet/test_people_flows.gd::test_ordinary_pub_list_admission_excludes_hero_and_requires_flags_and_colocation<br>tests/flows/test_pub_flow.gd::test_person_pool_requires_explicit_extension_declaration |  |
| ACC-M07-PEOPLE-C33 | 剧情加入：有空位写首个FF；总是写duty6、主角舰队与港口；满员只改人物（部分加入） | 1,3 | covered | tests/unit/fleet/test_people_contracts.gd::test_script_join_uses_first_free_slot_and_full_roster_is_partial_join |  |
| ACC-M07-PEOPLE-C34 | 技能位01谈判/02会计/04炮术/08测绘/10天文按位导入与显示 | 2,6 | covered | tests/unit/fleet/test_information_queries.gd::test_skill_highlight_uses_source_bit_order<br>tools/tests/test_state_tables.py::test_person_signed_experience_reserved_fleet_and_unused_skill_bits |  |
| ACC-M07-PEOPLE-C35 | 人物技能字节20/40/80废位不进入首版模型与新存档 | 3,7 | not_applicable | — | 与 ACC-M03-STATE-C17 采用同一已核规则：docs/research-gap-closure-2026-10-15.md 结论总表“人物技能字节 persons+0x30 的20/40/80位”确认正常流程恒为0，§137实施说明1明确首版不导入原版旧档且新存档不必保存废位。因此这三个废位的原字节透传不属于首版验收；若以后导入原版旧档须另立透传用例。仅适用于20/40/80，不免除其他未知有效业务位的保留约束。 |
| ACC-M07-PEOPLE-C36 | 损失与身份重用：世界损失/海上损失/战斗解散写集不同，具名与普通船长区分，月度再生复用ID不恢复旧人物 | 1,3 | covered | tests/flows/test_nation_personnel.gd::test_regeneration_independent_draw_order_and_save_roundtrip<br>tests/unit/combat/test_battle_writes.gd::test_disband_preserves_entities_and_rejects_missing_fleet<br>tests/unit/test_world_fleet_writes.gd::test_generic_ship_loss_clears_first_roster_and_membership_before_release<br>tests/unit/test_world_fleet_writes.gd::test_named_ship_loss_restores_first_roster_slot_before_release |  |
| ACC-M07-PEOPLE-C37 | 工资月结与年龄年结按模拟日历顺序执行，宿主计时不触发 | 5 | covered | tests/flows/test_time.gd::test_year_seam_runs_ordered_steps_and_wraps_age |  |
| ACC-M07-PEOPLE-C38 | 成长奖励生产者归各业务模块，人物模块只提供共同成长接口 | 1 | not_applicable | — | 合同remaining注明航海/战斗/决斗奖励生产者属各业务模块，不在ACC-M07-PEOPLE范围。 |
| ACC-M07-PEOPLE-C39 | 名册、工资与欠薪位经合法存档往返后继续月结结果一致 | 3,7 | covered | tests/flows/fleet/test_people_flows.gd::test_yearly_roster_wages_and_arrears_survive_store_roundtrip_then_continue_once |  |
| ACC-M07-PEOPLE-C40 | 扩展人物成长与雇佣使用ext随机流，不改变原版main序列 | 4,6 | covered | tests/flows/fleet/test_people_flows.gd::test_extension_person_growth_uses_ext_stream_and_keeps_main_sequence |  |

## ACC-M07-SHIPS

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M07-SHIPS-C01 | 当前10/储备30/实例40容量常量；实例与槽身份分离，储备描述符用局部槽、库存用逻辑槽 | 2,3 | covered | tests/flows/test_fleet.gd::test_reserve_local_slots_swap_compact_and_roundtrip<br>tests/flows/test_fleet.gd::test_uid_creation_release_and_cannon_mapping |  |
| ACC-M07-SHIPS-C02 | 英文DOS实例24字节/中文22字节等原内存布局与偏移 | 6 | not_applicable | — | 总体架构不复制原内存布局；宽度差异只作证据（docs/architecture/README.md）。 |
| ACC-M07-SHIPS-C03 | 分配：扫描0..39取首个空实例，写型号、模板材质/船员容量、炮位，货舱=容量-船员-炮位；新增不附船员与船长 | 1,2,3 | covered | tests/flows/test_fleet.gd::test_new_ship_default_crew_ratios<br>tests/unit/fleet/test_ship_lifecycle.gd::test_allocation_takes_first_free_instance_and_template_capacities |  |
| ACC-M07-SHIPS-C04 | 满40实例：原版覆盖实例0，按DEC-DEFECTS拒绝且不消耗身份 | 1,2 | covered | tests/unit/combat/test_battle_writes.gd::test_full_instance_pool_does_not_consume_identity_or_change_captain<br>tests/unit/fleet/test_ship_lifecycle.gd::test_full_forty_instances_reject_without_overwriting_instance_zero |  |
| ACC-M07-SHIPS-C05 | 空实例真正复用时结束旧uid、旧描述符悬空，新船取新uid | 3,7 | covered | tests/unit/combat/test_capture_flow.gd::test_reused_empty_instance_gets_new_uid_and_roundtrips_without_aliases<br>tests/unit/combat/test_release_fields.gd::test_release_then_purchase_retires_old_identity_and_store_roundtrips<br>tests/unit/combat/test_release_fields.gd::test_release_then_script_reserve_uses_same_instance_reclamation |  |
| ACC-M07-SHIPS-C06 | 二手取得：合格伙伴/满10换购选择、缓存紧缩保留原格、成功才写FF、资金不足239不写 | 1,3 | covered | tests/flows/test_shipyard_purchase.gd::test_used_full_active_fleet_exchanges_with_idle_mate_without_releasing_old_instance<br>tests/flows/test_shipyard_purchase.gd::test_used_page_build_days_follow_new_order_gates<br>tests/flows/test_shipyard_purchase.gd::test_used_trade_keeps_old_instance_and_clears_exact_sparse_stock_slot |  |
| ACC-M07-SHIPS-C07 | 付款先提交，再分配与命名；有预填名的命名页取消即沿用默认名放行、不回滚（DEC-SHIP-NAME-DEFAULT，产品差异）；命名后才给船长duty2；改舱取消保留已付订单 | 1,3 | covered | tests/flows/test_shipyard_purchase.gd::test_order_name_back_keeps_type_name_and_capacity_cancel_keeps_paid_pending |  |
| ACC-M07-SHIPS-C08 | 置换旧实例保留、复用非1/2描述符槽不叠加记录 | 3 | covered | tests/flows/test_fleet.gd::test_reuses_inactive_slot_without_duplicate_and_keeps_traversal_order<br>tests/flows/test_shipyard_purchase.gd::test_used_full_active_fleet_exchanges_with_idle_mate_without_releasing_old_instance<br>tests/flows/test_shipyard_purchase.gd::test_used_trade_keeps_old_instance_and_clears_exact_sparse_stock_slot |  |
| ACC-M07-SHIPS-C09 | 新订单：已有计时不进新列表，首格FF或工业门251，储备满377，全满进入换购 | 1,2 | covered | tests/flows/test_shipyard_purchase.gd::test_new_first_ff_and_industry_gate_return_251_without_reservation_or_mutation<br>tests/flows/test_shipyard_purchase.gd::test_new_reserve_full_reports_377_but_all_logical_slots_full_enters_exchange |  |
| ACC-M07-SHIPS-C10 | 订单计时每日递减，0与FF不变，不自动激活 | 2,5 | covered | tests/flows/test_nation_service.gd::test_daily_ownership_last_support_wins_and_prices_only_on_recovery<br>tests/flows/test_shipyard_purchase.gd::test_order_name_back_keeps_type_name_and_capacity_cancel_keeps_paid_pending |  |
| ACC-M07-SHIPS-C11 | 交付：拒绝保留完成订单；接受激活、分船长、计时FF、满编换购与转移；旧索引失效按uid修正 | 1,3 | covered | tests/flows/test_shipyard_purchase.gd::test_delivery_decline_retains_timer_and_accept_uses_idle_first_mate<br>tests/flows/test_shipyard_purchase.gd::test_delivery_full_fleet_trade_credit_cargo_and_uid_release |  |
| ACC-M07-SHIPS-C12 | 剧情F9/FA赠船：F9取首个空槽/实例并置建造中，FA激活首个建造中并分船长 | 1,3 | covered | tests/unit/combat/test_release_fields.gd::test_release_then_script_reserve_uses_same_instance_reclamation |  |
| ACC-M07-SHIPS-C13 | 转移：船员与炮数取较小值，炮数0不复制炮型；载重不超新货舱时直接复制，否则转货池（水粮/10） | 1,2 | covered | tests/flows/test_shipyard_purchase.gd::test_delivery_full_fleet_trade_credit_cargo_and_uid_release<br>tests/unit/fleet/test_ship_lifecycle.gd::test_delivery_transfer_takes_minimum_crew_and_guns_and_copies_cargo_when_it_fits<br>tests/unit/test_ship_cargo_pool.gd::test_extract_preserves_zero_goods_and_drops_only_supply_remainders |  |
| ACC-M07-SHIPS-C14 | 卖出与共同移除：半价入账封顶、非主角船长改6、实例失效保留记录、副比例25后50的原版写序 | 1,3 | covered | tests/flows/test_shipyard_flow.gd::test_flagship_sale_cancels_at_replacement_without_early_captain_change<br>tests/flows/test_shipyard_flow.gd::test_sale_half_credit_cash_cap_and_instance_release<br>tests/unit/combat/test_release_fields.gd::test_release_preserves_entities_names_and_navigation_byte |  |
| ACC-M07-SHIPS-C15 | 成对交换与整理：当前槽任何非1为孔，储备槽建造中2不动，仅活动船前移，身份不变 | 1,2,3 | covered | tests/flows/test_fleet.gd::test_posts_swap_captains_and_compaction_keep_uids<br>tests/flows/test_fleet.gd::test_reserve_local_slots_swap_compact_and_roundtrip<br>tests/flows/test_moor.gd::test_parent_cancel_still_compacts_without_mooring_or_charging<br>tests/unit/fleet/test_ship_lifecycle.gd::test_compaction_current_holes_include_building_reserve_keeps_building |  |
| ACC-M07-SHIPS-C16 | 俘获：命名前复制到独立玩家实例/槽，不删除敌方来源；满槽拒绝；无船长不开选择器 | 1,3,4 | covered | tests/unit/combat/test_battle_writes.gd::test_capture_copies_source_without_deleting_enemy_and_rejects_full_slot<br>tests/unit/combat/test_capture_flow.gd::test_capture_commits_before_name_retries_and_preserves_source<br>tests/unit/combat/test_capture_flow.gd::test_no_free_captain_does_not_open_picker_or_consume_rng |  |
| ACC-M07-SHIPS-C17 | 寄泊三项（寄存/取回/交换）保留船体与货舱身份 | 1,3 | covered | tests/flows/test_moor.gd::test_exchange_retains_active_captain_health_but_each_ships_own_goods<br>tests/flows/test_moor.gd::test_restore_can_swap_pending_current_ship_and_uses_first_captain<br>tests/flows/test_moor.gd::test_store_clears_crew_both_sides_and_keeps_body_and_cargo |  |
| ACC-M07-SHIPS-C18 | 船名中文7格上限，非法名重试，取消不回滚此前提交 | 1,2,6 | covered | tests/flows/test_fleet.gd::test_name_flow_cancel_validation_and_equipment_keep_previous_commit |  |
| ACC-M07-SHIPS-C19 | 取得、改名、装炮、交换、整理、释放均不消费随机 | 4 | covered | tests/unit/fleet/test_ship_lifecycle.gd::test_lifecycle_consumes_no_random_and_survives_store_roundtrip |  |
| ACC-M07-SHIPS-C20 | 船长消费者：交付/寄泊取回/FA读取自动候选首项，俘获命名前duty2，移除先降6再清船长字段 | 1,3 | covered | tests/flows/test_moor.gd::test_restore_can_swap_pending_current_ship_and_uses_first_captain<br>tests/flows/test_shipyard_purchase.gd::test_delivery_decline_retains_timer_and_accept_uses_idle_first_mate<br>tests/unit/combat/test_capture_flow.gd::test_capture_commits_before_name_retries_and_preserves_source<br>tests/unit/combat/test_release_fields.gd::test_release_preserves_entities_names_and_navigation_byte |  |
| ACC-M07-SHIPS-C21 | 整理、交换、释放后合法存档读回逐字段一致，继续分配不复用旧uid | 3,7 | covered | tests/unit/fleet/test_ship_lifecycle.gd::test_lifecycle_consumes_no_random_and_survives_store_roundtrip |  |
| ACC-M07-SHIPS-C22 | 扩展船型经同一分配路径取得，参数取自静态船型而非动态首船 | 6 | covered | tests/flows/test_fleet.gd::test_loaded_extension_ship_type_can_be_acquired_without_dynamic_template |  |
| ACC-M07-SHIPS-C23 | NPC补船只填描述符并引用40..64模板，不分配玩家动态实例或货舱 | 1,3 | covered | tests/unit/test_world_rebuild_writes.gd::test_npc_fill_reuses_template_without_dynamic_instance_or_inventory |  |
| ACC-M07-SHIPS-C24 | 赠船异常：活动满10拒绝531、无船长/同港待交付/无配额不分配 | 1,2 | covered | tests/flows/test_facility_boundaries.gd::test_gift_full_active_fleet_rejects_with_531_without_reservation<br>tests/flows/test_facility_boundaries.gd::test_gift_no_captain_same_port_pending_or_no_quota_do_not_allocate |  |
| ACC-M07-SHIPS-C25 | 建船不初始化库存+1C：空槽沿用残留健康度（开局模板或释放时留下的值），交换船槽时随整条记录换位 | 1,2,7 | covered | tests/flows/fleet/test_inventory_slot_health.gd::test_fresh_slot_takes_residue_and_release_leaves_it_for_next_ship<br>tests/flows/fleet/test_inventory_slot_health.gd::test_missing_table_falls_back_to_zero_with_diagnostic<br>tests/flows/fleet/test_inventory_slot_health.gd::test_real_template_gives_pieter_gift_ship_full_health_and_crew_survives_voyage<br>tests/flows/fleet/test_inventory_slot_health.gd::test_swap_moves_residue_with_the_whole_record |  |

## ACC-M07-SUMMARY

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M07-SUMMARY-C01 | 汇总只统计activity==1且不写状态、不取随机 | 1,3,4 | covered | tests/unit/test_fleet_summary.gd::test_independent_summary_vectors_and_chinese_gun_tables<br>tests/unit/test_fleet_summary.gd::test_panel_bottleneck_is_first_tied_active_and_uses_same_ship_fields<br>tests/unit/test_fleet_summary.gd::test_summary_queries_do_not_write_state_or_consume_random |  |
| ACC-M07-SUMMARY-C02 | Battles每船和累计低16位、负乘积商按u16比较 | 2,3 | covered | tests/unit/test_fleet_summary.gd::test_independent_summary_vectors_and_chinese_gun_tables<br>tests/unit/test_fleet_summary.gd::test_summary_signed_product_and_unsigned_min |  |
| ACC-M07-SUMMARY-C03 | crew/cannons低16累加、当前耐久最小、健康u32加权 | 2 | covered | tests/unit/test_fleet_summary.gd::test_independent_summary_vectors_and_chinese_gun_tables |  |
| ACC-M07-SUMMARY-C04 | 零船员健康0、无活动船/无玩家舰队默认与无效引用诊断 | 1,2 | covered | tests/unit/fleet/test_summary_contracts.gd::test_summary_defaults_without_fleet_or_active_ship_and_invalid_reference<br>tests/unit/test_fleet_summary.gd::test_independent_summary_vectors_and_chinese_gun_tables |  |
| ACC-M07-SUMMARY-C05 | 面板估速最低船平手取首，不改变实际航速 | 2,3,5 | covered | tests/unit/test_fleet_summary.gd::test_panel_bottleneck_is_first_tied_active_and_uses_same_ship_fields<br>tests/unit/test_fleet_summary.gd::test_summary_queries_do_not_write_state_or_consume_random |  |
| ACC-M07-SUMMARY-C06 | 炮菜单0..6映射炮型1..7，0为未装备 | 1,2,6 | covered | tests/flows/test_fleet.gd::test_equipment_flow_price_then_cancel_preserves_paid_cannons<br>tests/unit/fleet/test_condition_contracts.gd::test_equipment_without_economy_or_out_of_domain_type_writes_nothing |  |
| ACC-M07-SUMMARY-C07 | 同型累加/异型替换，付款后取消保留已提交装备 | 1,3 | covered | tests/flows/test_fleet.gd::test_equipment_flow_price_then_cancel_preserves_paid_cannons<br>tests/flows/test_fleet.gd::test_uid_creation_release_and_cannon_mapping |  |
| ACC-M07-SUMMARY-C08 | 道具佩戴三组互斥、类别拒绝、稳定ID与扩展内容 | 1,2,3,6 | covered | tests/flows/world/test_item_use_flow.gd::test_equipment_rebuilds_three_groups_and_clears_invalid_equipped_type<br>tests/flows/world/test_item_use_flow.gd::test_unequip_and_rejected_equipment<br>tests/unit/fleet/test_summary_contracts.gd::test_extension_item_equips_through_same_three_groups_by_stable_id |  |
| ACC-M07-SUMMARY-C09 | MENU26十入口按原顺序分派，6..9与未研究字段诊断 | 1,2,6 | covered | tests/flows/fleet/test_info_menu_dispatch.gd::test_menu26_entries_zero_to_five_dispatch_in_original_order<br>tests/flows/fleet/test_info_menu_flow.gd::test_unwired_entries_return_to_menu_without_child_wait |  |
| ACC-M07-SUMMARY-C10 | MENU26取消/空列表/禁用行不改状态和模拟时间 | 1,2,3,5 | covered | tests/flows/fleet/test_info_menu_dispatch.gd::test_menu26_port_gate_empty_lists_and_cancel_keep_state_and_time<br>tests/flows/fleet/test_info_menu_flow.gd::test_person_panel_returns_to_list_then_menu_without_writing_state<br>tests/flows/fleet/test_r7_review1_information.gd::test_discovery_lookup_keeps_events_and_state_unchanged |  |
| ACC-M07-SUMMARY-C11 | 人物/船只/舰队/国家四面板字段逐研究合同显示 | 2,6 | covered | tests/unit/fleet/test_information_queries.gd::test_person_info_keeps_source_width_and_excludes_luck_row<br>tests/unit/fleet/test_information_queries.gd::test_ship_info_uses_verified_load_and_does_not_refresh_cache<br>tests/unit/fleet/test_summary_contracts.gd::test_own_fleet_panel_six_fields_without_health_and_empty_fleet_message |  |
| ACC-M07-SUMMARY-C12 | 怀表中文版20/40分与英文AM/PM差异绑定 | 2,5,6 | covered | tests/unit/fleet/test_summary_contracts.gd::test_chinese_watch_all_ticks_use_24_hour_and_twenty_minute_steps<br>tests/unit/world/test_item_use_rules.gd::test_watch_and_grade_use_chinese_integer_formulas |  |
| ACC-M07-SUMMARY-C13 | 信息窗panel与选择列表choose分离，等待随机可追溯 | 4,5 | covered | tests/flows/app/test_panel_wait.gd::test_verified_panels_follow_original_wait_routine |  |
| ACC-M07-SUMMARY-C14 | 资源文案外键全可解析，中文原件地址与英文逐项分开 | 6 | covered | tests/data/test_information_text_content.gd::test_real_information_fields_and_nested_refs_resolve_without_text_errors |  |
| ACC-M07-SUMMARY-C15 | 合法保存边界读取装备，面板不新增存档入口 | 3,7 | covered | tests/unit/fleet/test_summary_contracts.gd::test_equipment_and_panels_survive_store_roundtrip_without_new_save_entry |  |
| ACC-M07-SUMMARY-C16 | 舰队汇总查询不改变完整状态（含随机域） | 3,4 | covered | tests/unit/test_fleet_summary.gd::test_summary_queries_do_not_write_state_or_consume_random |  |
| ACC-M07-SUMMARY-C17 | Battles负乘积商按u16比较的独立向量结果310 | 2 | covered | tests/unit/test_fleet_summary.gd::test_summary_signed_product_and_unsigned_min |  |
| ACC-M07-SUMMARY-C18 | 独立summary.json全部battle/summary向量及中文炮表逐项对照 | 2,6 | covered | tests/unit/test_fleet_summary.gd::test_independent_summary_vectors_and_chinese_gun_tables |  |
| ACC-M07-SUMMARY-C19 | 最低估速平手取首船，activity2排除，字段来自同一船 | 2,3 | covered | tests/unit/test_fleet_summary.gd::test_panel_bottleneck_is_first_tied_active_and_uses_same_ship_fields |  |
| ACC-M07-SUMMARY-C20 | MENU26人物窗口关闭回列表，两级取消消耗全部脚本而完整状态不变 | 1,3,4 | covered | tests/flows/fleet/test_info_menu_flow.gd::test_person_panel_returns_to_list_then_menu_without_writing_state |  |
| ACC-M07-SUMMARY-C21 | MENU26第6..9入口不打开子菜单，五次菜单后返回且完整状态不变 | 1,3 | covered | tests/flows/fleet/test_info_menu_flow.gd::test_unwired_entries_return_to_menu_without_child_wait |  |
| ACC-M07-SUMMARY-C22 | 己船水19/粮29/材料3/弹4/货7/炮5的补给17与总载34，缓存999不改 | 2,3 | covered | tests/unit/fleet/test_information_queries.gd::test_ship_info_uses_verified_load_and_does_not_refresh_cache |  |
| ACC-M07-SUMMARY-C23 | 空货物ID不显示残存65535数量，原数量不改 | 1,2,3 | covered | tests/unit/fleet/test_information_queries.gd::test_empty_cargo_does_not_show_stale_amounts |  |
| ACC-M07-SUMMARY-C24 | 主公金币123456分成3456/12，贡献[0,100,255]显示[100,0,155]且零写入 | 2,3,6 | covered | tests/unit/fleet/test_information_queries.gd::test_lord_money_and_relations_are_derived_without_mutation |  |
| ACC-M07-SUMMARY-C25 | 敌舰队无玩家库存按25/50默认分工，crew100/耐久50结果战力125 | 2,3 | covered | tests/unit/fleet/test_information_queries.gd::test_enemy_fleet_summary_uses_default_shares_without_inventory |  |
| ACC-M07-SUMMARY-C26 | 真实目录T3/T6字段、嵌套TextRef及256命令位×两侧在简繁两语言无缺键/缺参 | 6 | covered | tests/data/test_information_text_content.gd::test_real_information_fields_and_nested_refs_resolve_without_text_errors |  |
| ACC-M07-SUMMARY-C27 | InfoWindow两行active真/假改变单元格外观，inactive行不禁用且确认不发answered | 1,6 | covered | tests/game/test_shared_widgets.gd::test_information_skill_activity_changes_appearance_not_selection |  |
| ACC-M07-SUMMARY-C28 | 货物空槽-1不触发查表诊断，非空无效ID9999仍记录goods的data.id_missing | 1,2,6 | covered | tests/unit/fleet/test_information_queries.gd::test_empty_cargo_does_not_show_stale_amounts |  |
| ACC-M07-SUMMARY-C29 | 单一survey技能向量只点亮五个技能字段的首项 | 2,6 | covered | tests/unit/fleet/test_information_queries.gd::test_skill_highlight_uses_source_bit_order |  |
| ACC-M07-SUMMARY-C30 | 原人物稳定键original:person:5重映射后使用专属爵位表，扩展键使用普通表 | 2,6 | covered | tests/unit/fleet/test_information_queries.gd::test_rank_table_uses_original_person_key_after_id_remapping |  |
| ACC-M07-SUMMARY-C31 | FleetService公开信息投影拒绝invalid并保留person字段、panel ID和完整状态 | 1,3 | covered | tests/unit/fleet/test_information_queries.gd::test_service_panel_projection_preserves_fields_and_rejects_invalid_info |  |
| ACC-M07-SUMMARY-C32 | MENU26第5..9项（积载一览报价提示、发现物、航海图、航海日志、海港地图）真实窗口 | 1,6 | blocked | — | 7海图完整交互与9世界地图（231AF绘制/缩放/点击循环）仍缺现代交互规格，五项未全部完成，保留blocked。 |
| ACC-M07-SUMMARY-C33 | MENU26可用位A14C/A14D（无活动船、航海图、日志、海港地图、发现物）灰显 | 1,2 | blocked | — | 研究写明可用条件存在但“此处不新增实现要求”；是否灰显需主导决定后实现。 |
| ACC-M07-SUMMARY-C34 | 港内经键盘打开MENU26的可达性 | 1,5 | blocked | — | 研究未证：港内完整键盘入口可达性未核（m5-a-research 未知清单）。 |
| ACC-M07-SUMMARY-C35 | 面板格式化遇长中文/超宽数值的截断规则 | 2,6 | blocked | — | 研究未证：共用formatter截断规则未核，且表现层K15未装配（#152 二）。 |
| ACC-M07-SUMMARY-C36 | 海上常驻健康显示族（D328..D5E6，含写load_cache）的中文逐式生产 | 2,3 | blocked | — | 研究未证：中文精确加权生产起点仍需独审（m5-a-research 舰队节末段）。 |

## ACC-M08-EXPLORE

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M08-EXPLORE-C01 | 宝图按随身20槽序选首个原版80..89（含端点），跳过空槽、非宝图79/90与扩展同号物品 | 1,2,6 | covered | tests/flows/world/test_treasure_acceptance.gd::test_first_original_map_80_to_89_in_bag_order_skips_empty_other_and_extension |  |
| ACC-M08-EXPLORE-C02 | 无地图、地图目标地点缺失或经济服务缺失时早退：无UI、无随机、状态不变 | 1,3,4 | covered | tests/flows/world/test_treasure_acceptance.gd::test_no_map_missing_target_or_economy_rejects_without_draw_ui_or_write |  |
| ACC-M08-EXPLORE-C03 | 定位先经度R2后纬度R2，二者发生在785确认之前；确认取消同样已消耗两次 | 1,4 | covered | tests/flows/test_treasure_map.gd::test_cancel_and_exact_funds_both_consume_two_draws_and_preserve_bag<br>tests/flows/world/test_treasure_acceptance.gd::test_longitude_r2_then_latitude_r2_happen_before_confirmation |  |
| ACC-M08-EXPLORE-C04 | 确认取消、余额0/19999/20000/2^31与20001/6亿：signed32严格>20000门，成功扣20000，地图不消耗 | 1,2,3 | covered | tests/flows/test_city_entry_family.gd::test_building_seven_treasure_map_pay_and_refuse<br>tests/flows/test_treasure_map.gd::test_cancel_and_exact_funds_both_consume_two_draws_and_preserve_bag<br>tests/flows/test_treasure_map.gd::test_paid_map_reports_coordinates_without_consuming_map<br>tests/flows/world/test_treasure_acceptance.gd::test_cancel_and_balance_boundaries_signed_strict_gate_and_map_kept |  |
| ACC-M08-EXPLORE-C05 | 定位坐标四象限、经度1080反射边界、南北符号边界与5度阶段截断，R2上下界独立向量 | 2,4,6 | covered | tests/flows/world/test_treasure_acceptance.gd::test_locate_quadrants_reflection_and_five_degree_truncation_vectors<br>tests/unit/test_explore.gd::test_report_special_hundred_reward_and_locate_draw_order |  |
| ACC-M08-EXPLORE-C06 | 确认或坐标文本等待中读档替换状态时，不向旧owner补写后续扣款或消息 | 1,3,4 | covered | tests/flows/world/test_treasure_acceptance.gd::test_load_during_confirm_or_text_stops_old_owner_writes |  |
| ACC-M08-EXPLORE-C07 | 宝图确认与文本的宿主等待单位不推进模拟日历；只有是/否等待按单位追加R100 | 4,5 | covered | tests/flows/world/test_treasure_acceptance.gd::test_host_waits_do_not_advance_simulation_clock_or_draw |  |
| ACC-M08-EXPLORE-C08 | 宝图确认785、余额拒绝239与坐标消息786/783/126..129/784的真实简繁文案外键 | 6 | covered | tests/data/test_world_text_content.gd::test_treasure_map_confirm_and_coordinates_render_in_one_box |  |
| ACC-M08-EXPLORE-C09 | 海上允许边界存档读档：扣款后的余额、宝图槽与目标地点完整恢复，继续定位不重复扣款 | 3,7 | covered | tests/flows/world/test_treasure_acceptance.gd::test_save_after_payment_reloads_once_paid_map_and_target_then_continues |  |
| ACC-M08-EXPLORE-C10 | 探索/发现/报告其余范围：100地点、初始化98域与中文类型1/5伤亡 | 1,2,3,4,5,6,7 | not_applicable | — | 已拆分为 C11..C42，本编号保留不再承载语义。 |
| ACC-M08-EXPLORE-C11 | 真实内容包100个原版地点：键0..99齐全，类型0..7计数与难度样本符合研究 | 2,6 | covered | tests/data/test_discovery_content.gd::test_real_discovery_table_has_100_original_sites_type_counts_and_samples |  |
| ACC-M08-EXPLORE-C12 | 地点026图片选择子132请求KAO成员260越界的显示边界 | 6 | blocked | — | 研究将026图片越界留待PRD决定（REQ-M08-EXPLORE behavior“026图260越界留决策”），且DiscoveryDef尚无图片字段；产品决定前不实现。 |
| ACC-M08-EXPLORE-C13 | 初始化受控抽样：阶段1拒绝重复后清50个80位，阶段2需80置且content<90，十幅宝图链接80+k→地点 | 1,2,4 | covered | tests/flows/world/test_explore_acceptance.gd::test_init_controlled_rejection_draws_match_research_bookkeeping |  |
| ACC-M08-EXPLORE-C14 | 初始化只动ID0..97的80位与content，保留其他标志；98/99记录与图像整体不变 | 3 | covered | tests/flows/test_exploration_init.gd::test_original_rejection_pool_preserves_special_sites_and_all_unrelated_flags |  |
| ACC-M08-EXPLORE-C15 | 初始化域按原版序号而非注册表顺序；扩展地点不进R98池；已随机化模板或经济缺失拒绝且不取随机 | 1,6 | covered | tests/flows/test_exploration_init.gd::test_original_ordinals_not_registry_order_determine_random_sites<br>tests/flows/world/test_explore_acceptance.gd::test_init_rejects_randomized_template_or_missing_economy_without_draws |  |
| ACC-M08-EXPLORE-C16 | 瞭望判定：近框<=2绕过雾/视窗/随机，远处需<=max(2,半径)、非雾、在24格视窗内，R200<直觉；远候选失败结束整次扫描 | 2,4 | covered | tests/flows/test_lookout_flow.gd::test_far_failed_first_port_stops_before_near_site<br>tests/flows/test_lookout_flow.gd::test_telescope_cache_is_departure_id24_only<br>tests/unit/test_lookout.gd::test_near_fog_and_boundary_skip_draws_far_failure_consumes_one |  |
| ACC-M08-EXPLORE-C17 | 瞭望扫描顺序与写入：港先于地点、跳过已知/排除；港发现OR10日志9、名声25×经济+1C（补给港50）、0奖励不显示；地点只置40、名声50 | 1,3 | covered | tests/flows/test_lookout_flow.gd::test_near_site_marks_rumor_only_and_grants_fifty_without_rng<br>tests/flows/world/test_explore_acceptance.gd::test_lookout_port_found_first_with_economy_fame_log9_and_zero_reward_silent<br>tests/flows/world/test_explore_acceptance.gd::test_lookout_uses_highest_party_intuition_and_skips_known_or_flagged_entries |  |
| ACC-M08-EXPLORE-C18 | 瞭望入口门：当前在港不扫描；同tick海上事件已消费则跳过瞭望 | 1,4 | covered | tests/flows/test_lookout_flow.gd::test_consumed_event_skips_lookout_and_refreshes_cached_range<br>tests/flows/world/test_explore_acceptance.gd::test_lookout_in_port_scans_nothing |  |
| ACC-M08-EXPLORE-C19 | 登陆入口：村落先439后440，开放陆地仅440；拒绝无随机且地点置FF；接受/重开各取一次R100，泉水=luck×W>draw，重开清友好度 | 1,4 | covered | tests/flows/test_landing.gd::test_entry_decline_has_no_draw_and_accept_wait_has_one_r100<br>tests/flows/world/test_explore_acceptance.gd::test_open_land_shows_only_440_and_spring_uses_luck_times_water_against_r100<br>tests/flows/world/test_explore_acceptance.gd::test_reentry_skips_confirmation_rerolls_spring_and_resets_friendship |  |
| ACC-M08-EXPLORE-C20 | 村落菜单5项/陆地菜单4项不可取消；离开417否回菜单、是清锚定；等待按村落/水源写landing_kind 3/1/2并交回海上父层，不推进时钟 | 1,3,5 | covered | tests/flows/test_landing.gd::test_entry_decline_has_no_draw_and_accept_wait_has_one_r100<br>tests/flows/world/test_explore_acceptance.gd::test_land_menu_four_commands_noncancellable_sail_no_then_yes<br>tests/flows/world/test_explore_acceptance.gd::test_wait_sets_landing_kind_by_village_and_water_and_keeps_clock |  |
| ACC-M08-EXPLORE-C21 | 中文搜索：食粮门先于重复432，阈值floor(7智/20)+floor(3运/20)+u8友好度后u8截断且严格大于；1/5显示430，其他431，类型0宝箱事件先于公告 | 1,2,4,6 | covered | tests/flows/test_landing.gd::test_chinese_types_one_and_five_share_casualties_without_extra_random<br>tests/flows/test_landing.gd::test_every_hit_path_shows_the_discovery_card_after_marking<br>tests/flows/test_landing.gd::test_food_gate_precedes_already_discovered_and_strict_threshold<br>tests/flows/world/test_explore_acceptance.gd::test_search_threshold_strict_with_u8_wrapped_friendship_vectors<br>tests/flows/world/test_explore_acceptance.gd::test_search_type0_chest_before_431_other_types_431_and_no_rewards_or_draws<br>tests/unit/test_explore.gd::test_search_uses_low_friendship_byte_and_wraps_final_score |  |
| ACC-M08-EXPLORE-C22 | 伤亡算术：百分比与每船低16位有符号乘积/100，0损失仍显示427（中文无584区分、无至少1人） | 2,6 | covered | tests/flows/test_landing.gd::test_chinese_types_one_and_five_share_casualties_without_extra_random<br>tests/flows/world/test_explore_acceptance.gd::test_crew_loss_signed_low16_product_vectors_from_research<br>tests/flows/world/test_explore_acceptance.gd::test_type_one_zero_loss_still_shows_427_with_total_zero<br>tests/unit/test_explore.gd::test_chinese_casualty_percentage_and_unsigned_charm_underflow |  |
| ACC-M08-EXPLORE-C23 | 赠礼：确认433，首个signed16食粮>=20的活动船扣20，友好度WORD+5回绕后显示434；无合适船435；取消无写入 | 1,2,3 | covered | tests/flows/test_landing.gd::test_gift_signed_food_gate_word_friendship_and_cancel |  |
| ACC-M08-EXPLORE-C24 | 掠夺：确认436后R5→437（(R+2)×10桶）→R4==0时438与伤亡；魅力按u16 min减至多2后取u8、运气减min(2,运)；友好度清0 | 1,2,4 | covered | tests/flows/test_landing_boundaries.gd::test_plunder_cancel_zero_draws_and_accepted_two_draws_preserves_charm_wrap<br>tests/flows/world/test_explore_acceptance.gd::test_plunder_charm_full_byte_domain_matches_unsigned_min_formula<br>tests/flows/world/test_explore_acceptance.gd::test_plunder_r4_zero_counterattack_then_charm_luck_and_food_amount<br>tests/unit/test_explore.gd::test_chinese_casualty_percentage_and_unsigned_charm_underflow |  |
| ACC-M08-EXPLORE-C25 | 采水：W=0先确认424；无泉425；容量0显示422；数量取消不写；确认n（含0）存(trunc_s16(旧水)/10+n)×10丢弃零头 | 1,2 | covered | tests/flows/test_landing.gd::test_water_confirmed_zero_discards_fraction_and_cancel_leaves_it<br>tests/flows/world/test_explore_acceptance.gd::test_water_w0_decline_dry_spring_and_zero_capacity_branches<br>tests/unit/test_explore.gd::test_water_discards_fraction_even_zero_confirmation_and_repair_rounds_up |  |
| ACC-M08-EXPLORE-C26 | 宝物置换：地点(flags&F0)==A0时显示431并替换首个u8(袋物−宝物)==F6的地图；无图袋不变但仍置10 | 1,3 | covered | tests/flows/test_landing_boundaries.gd::test_treasure_without_map_still_sets_reported_and_duplicate_map_replaces_first |  |
| ACC-M08-EXPLORE-C27 | 修理：418全满、419木材总数0、420所选部件缺0；上限min_u16(总量,trunc_s16(缺+4)/5)，取消不写，确认q按船序扣木材，部件=min(目标,当前+5q)，最大耐久不变 | 1,2,3 | covered | tests/flows/test_landing_boundaries.gd::test_repair_zero_cancel_and_one_material_distinct_commit_boundaries<br>tests/flows/world/test_explore_acceptance.gd::test_repair_all_full_no_lumber_and_component_full_messages<br>tests/unit/test_explore.gd::test_water_discards_fraction_even_zero_confirmation_and_repair_rounds_up |  |
| ACC-M08-EXPLORE-C28 | 收藏家报告：候选80清20置10清，空列表仅484；取消无写；金=(5−系数)×(q==100?4:1)×q×50，名声(q==100?15:8)×q；6亿与50000上限；消息486+floor(q/25)；现金→名声→置10 | 1,2,3 | covered | tests/flows/test_city_entry_family.gd::test_collector_cap_compares_wrapped_sum_signed_not_remaining<br>tests/flows/test_city_entry_family.gd::test_joao_real_content_contract_search_report_save_restore<br>tests/flows/test_discovery_reports.gd::test_collector_cancel_keeps_money_fame_and_discovery<br>tests/flows/test_discovery_reports.gd::test_collector_reward_and_report_bit_commit_without_rng<br>tests/flows/world/test_explore_report_acceptance.gd::test_report_candidates_filter_empty_484_and_message_band_and_commit_order<br>tests/flows/world/test_explore_report_acceptance.gd::test_report_reward_vectors_all_difficulty_bands_and_coefficients<br>tests/unit/test_explore.gd::test_report_special_hundred_reward_and_locate_draw_order |  |
| ACC-M08-EXPLORE-C29 | 收藏家契约与菜单：问候477/478，未签约只开Contract、已签约只开Discovery/Rumor；481否→482无写，是→清其他收藏家位、置当前、483；无费用无时钟 | 1,3 | covered | tests/flows/test_city_entry_family.gd::test_building_seven_missing_resident_shows_933_without_random<br>tests/flows/test_city_entry_family.gd::test_building_seven_opens_collector_contract_and_reports<br>tests/flows/world/test_explore_report_acceptance.gd::test_collector_active_greeting_478<br>tests/flows/world/test_explore_report_acceptance.gd::test_collector_greeting_masks_and_contract_decline_or_accept |  |
| ACC-M08-EXPLORE-C30 | 传闻：取首个ID0..49且80/40清；无则491；R80<=运气给真坐标（5度截断无噪声）只取1次；否则R72、R27并保留恒为南半球的原版缺陷；不改发现位 | 1,4 | covered | tests/flows/test_discovery_reports.gd::test_rumor_first_original_candidate_false_branch_preserves_south_bug<br>tests/flows/world/test_explore_report_acceptance.gd::test_rumor_first_eligible_true_branch_exact_coordinates_and_none_491 |  |
| ACC-M08-EXPLORE-C31 | 地图学者契约与菜单：需制图技能；确认447后清所有type1契约位、置当前、清未报告1194；拒绝499无写；Report选择后本次访问禁用；Locate可用性入场时一次判定 | 1,3 | covered | tests/flows/test_city_entry_family.gd::test_building_seven_cartographer_contract_accept_and_skill_refusal<br>tests/flows/test_discovery_reports.gd::test_cartographer_contract_requires_skill_and_confirm_before_switching<br>tests/flows/test_discovery_reports.gd::test_cartographer_report_is_disabled_for_visit_even_when_empty |  |
| ACC-M08-EXPLORE-C32 | 地图学者“学习”命令的价格、扣款与技能写入 | 1,3 | covered | tests/flows/world/test_skill_teaching.gd::test_cartographer_insufficient_money_and_decline_do_not_commit<br>tests/flows/world/test_skill_teaching.gd::test_cartographer_shortfall_names_menu43_label_without_price<br>tests/flows/world/test_skill_teaching.gd::test_cartographer_teaches_for_charm_price_and_disables_option<br>tests/unit/test_teaching_rules.gd::test_price_keeps_low_word_before_cap<br>tests/unit/test_teaching_rules.gd::test_with_skill_orders_by_original_bits |  |
| ACC-M08-EXPLORE-C33 | 制图报告：未报告0仅506；>=3300填满4050位并507；金20×(5−系数)×pending，名声+=min(50000−旧,低16位(5×pending))，未完成509；最后清1194 | 1,2 | covered | tests/flows/test_city_entry_family.gd::test_cartographer_cap_keeps_signed_remaining_comparison<br>tests/flows/test_discovery_reports.gd::test_chart_completion_keeps_total_and_padding_and_pays_pending_once<br>tests/flows/world/test_explore_report_acceptance.gd::test_chart_report_gold_fame_low16_vectors_and_pending_zero |  |
| ACC-M08-EXPLORE-C34 | 海图位图：45行×12字节、列%90回绕、行0..44截断；初始化例程置130格且每次调用总数+130不动未报告；揭图只计新位并同时加总数与未报告；完成填充不改计数 | 2,3 | covered | tests/flows/test_discovery_reports.gd::test_chart_completion_keeps_total_and_padding_and_pays_pending_once<br>tests/flows/test_npc.gd::test_chart_reveal_waits_for_clamped_simulation_window_change<br>tests/flows/world/test_explore_report_acceptance.gd::test_new_game_chart_routine_adds_130_each_call_and_bottom_row_clamps<br>tests/unit/test_chart.gd::test_padding_init_reveal_wrap_and_finish_do_not_rewrite_counters |  |
| ACC-M08-EXPLORE-C35 | 登陆中存档读档后经海上菜单重新上岸：恢复原登陆地点与水源并重抽泉水、清友好度 | 7 | covered | tests/flows/test_r7_voyage_boundaries.gd::test_desert_landing_wait_reload_reopens_landing_menu |  |
| ACC-M08-EXPLORE-C36 | 存档读档保留地点标志/内容、宝图目标、海图位图与两计数（含65535）及landing_kind | 7 | covered | tests/flows/world/test_explore_report_acceptance.gd::test_discovery_flags_chart_and_landing_kind_roundtrip_through_save_store |  |
| ACC-M08-EXPLORE-C37 | 建筑7父层进入收藏家/地图学者（CollectorFlow/CartographerFlow）的城市入口 | 1 | blocked | — | 建筑7父层已接入 NotableFacilityFlow，类别0/1接收藏家/制图学者，tests/flows/test_city_entry_family.gd 已有生产入口组合回归，旧 app.building_seven_unwired 理由失效。居民类别2/3仍为 app.notable_category_unwired；父层全部类别、返回/切状态语义尚无本编号完整断言映射，不能以已有样本推广全族，保留 blocked。 |
| ACC-M08-EXPLORE-C38 | 登陆后的额外地点父层与航行结束态（LANDED）对世界服务的接线 | 1 | covered | tests/flows/app/test_sea_landing_parent.gd::test_landing_wait_continues_voyage_instead_of_returning_to_title |  |
| ACC-M08-EXPLORE-C39 | 发现港口写航海日志类型9与发现卡片的持久记录 | 3,7 | covered | tests/flows/test_voyage_log.gd::test_arrival_logs_days_and_port_with_calendar_date<br>tests/flows/test_voyage_log.gd::test_declined_arrival_writes_nothing<br>tests/flows/test_voyage_log.gd::test_departure_logs_supply_days_after_confirmation<br>tests/flows/test_voyage_log.gd::test_full_log_drops_oldest_and_new_game_clears<br>tests/flows/test_voyage_log.gd::test_menu26_item8_pages_from_last_and_reads_port_names<br>tests/flows/test_voyage_log.gd::test_purchase_logs_goods_price_and_quantity<br>tests/flows/test_voyage_log.gd::test_single_page_only_waits_and_battle_text_uses_menu52_53 |  |
| ACC-M08-EXPLORE-C40 | 探索消息427..509与地点名称/类别/描述的真实简繁文案外键 | 6 | covered | tests/data/test_world_text_content.gd::test_explore_messages_carry_category_discovery_and_direction_names |  |
| ACC-M08-EXPLORE-C41 | 探索族宿主计时（动画/等待时长）语义 | 5 | not_applicable | — | 探索合同全部为UI应答与规则写入，没有宿主计时或演出时长语义；模拟时间由MOD04父层持有（C20）。 |
| ACC-M08-EXPLORE-C42 | 英文版对照差异（439/440互斥、搜索R16与1404分支、584/583/582附加消息、英文COLONY 293字节记录） | 6 | not_applicable | — | 本项目以DOS中文版为主合同；英文对照规则不实现，按REQ版本边界不得互相改标。 |

## ACC-M08-NATION

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M08-NATION-C01 | 月末国家子链顺序：季节许可→银行→港口投资/行情→利润→目标/策略/目的港→关系→三类补船→重启→援助→人员再生→对手成长→对手补船→工资，全部装配不跳过 | 1,5 | covered | tests/flows/world/test_nation_acceptance.gd::test_month_end_and_midnight_chains_run_in_contract_order |  |
| ACC-M08-NATION-C02 | 午夜子链顺序：清日标志→共享日+1→补给/灾害→100港刷新→30女侍/调查计数→香油递减 | 5 | covered | tests/flows/world/test_nation_acceptance.gd::test_month_end_and_midnight_chains_run_in_contract_order |  |
| ACC-M08-NATION-C03 | 月长31/28/…与二月原版缺陷：算法年=1500+yearbyte，仅y%100==0且y%400!=0闰；1522..1553全部28日 | 2,5 | covered | tests/flows/world/test_nation_acceptance.gd::test_month_lengths_keep_original_february_defect |  |
| ACC-M08-NATION-C04 | 日历本体（tick0..71、E31初始tick、宿舍午夜24、战略追赶、年末>52结束、读档哨兵F0）由MOD04承担 | 5 | not_applicable | — | 时钟、年结与追赶语义归 ACC-M04-CLOCK（C01/C06/C07 等）与 MOD04 时间流程，在本族重复列出会造成双重归属。 |
| ACC-M08-NATION-C05 | 普通国家目标：候选0..6除自身，u16低16商trunc(relation*profit/100)，严格更小更新→平分取最低ID；无更小时保留中文默认7；负利润商回绕为大值 | 1,2,6 | covered | tests/flows/world/test_nation_acceptance.gd::test_target_ties_lowest_id_default_seven_and_low16_quotient |  |
| ACC-M08-NATION-C06 | 友好度过门：R(180-aggression)+100<abs_s16(200-friendship)→目标7；中文无主角同国排除；R(1)仍推进种子 | 2,4,6 | covered | tests/flows/world/test_nation_acceptance.gd::test_plan_runs_all_targets_then_strategies_then_destinations<br>tests/flows/world/test_nation_acceptance.gd::test_target_friendship_gate_boundaries<br>tests/unit/test_nation_math.gd::test_target_scores_ties_and_chinese_friendship_gate |  |
| ACC-M08-NATION-C07 | 海盗目标：候选0..5，最大u16((100-r)*profit)LOW16，严格更大，初值0/目标0；随后R50同一阈值→7 | 2,4 | covered | tests/flows/world/test_nation_acceptance.gd::test_pirate_target_low16_maximum_and_r50_gate |  |
| ACC-M08-NATION-C08 | 国家三轮：全部目标→全部策略→全部目的港；RNG次序6×R(180-a)+R50，再6×R90/R120(+条件R3)，再目的港R5；目标7持久不改，海盗不进目的港 | 3,4 | covered | tests/flows/world/test_nation_acceptance.gd::test_plan_runs_all_targets_then_strategies_then_destinations |  |
| ACC-M08-NATION-C09 | 国家策略：own>target(s16)→R90否则R120；aggression>roll→进攻，tentative3/6被fallthrough覆盖为target>own?4:5；否则R3→0..2；海盗target7→7否则8无随机 | 1,2,4 | covered | tests/flows/world/test_nation_acceptance.gd::test_strategy_profit_bound_and_offensive_fallthrough |  |
| ACC-M08-NATION-C10 | 目的港候选谓词：0/6中立6；1本国去本国首都；2固定75..92；3主角low3国去其首都；4/5目标国去其首都（目标7解析主角国） | 1,2 | covered | tests/flows/world/test_nation_acceptance.gd::test_destination_mode_candidate_predicates |  |
| ACC-M08-NATION-C11 | 目的港扫描：ID序逐个R5==0选中，全失败从头重扫（无固定上限）；零候选临时0/6→1、1→2、3/4/5→0，只写+4目的港不改策略 | 1,3,4 | covered | tests/flows/test_nation_service.gd::test_strategy_uses_fallback_destination_without_rewriting_strategy<br>tests/flows/world/test_nation_acceptance.gd::test_destination_restarts_scan_and_temporary_fallback_keeps_strategy |  |
| ACC-M08-NATION-C12 | 普通国家坏模式7/8读邻接外交字节作为谓词 | 2 | blocked | — | 原版越表读取外交邻接字节的结果未研究闭合，属 NR-M3E-02 国家异常表域；#152 第四节 TODO(needs-research) 集中处理。 |
| ACC-M08-NATION-C13 | 外交分类：g(s16半值截断)×s(同盟/封锁/无)×b=(r+9)/40 查36格表；码0..6字面，7..10各一次R100/R100/R20/R10，存(old&F0)\|result | 2,4 | covered | tests/unit/test_nation_math.gd::test_chinese_diplomacy_cells_and_conditional_random_draws |  |
| ACC-M08-NATION-C14 | 关系桶边界r=0/30/31/70/71/110与带符号半值截断（-1/2=0） | 2 | covered | tests/flows/world/test_nation_acceptance.gd::test_relation_bucket_boundaries_and_signed_halving |  |
| ACC-M08-NATION-C15 | 关系r>110（正常0..100之外）访问36格表之外 | 2 | blocked | — | 原版越表读取的邻接内存结果未研究（NR-M3E-02），#152 第四节 TODO(needs-research)。 |
| ACC-M08-NATION-C16 | 有向对a0..5×b0..5原位更新：对角整字节清零；后序对读取已改关系；状态==1双向写u8(反向关系+R5+3) | 3,4 | covered | tests/flows/test_nation_service.gd::test_diplomacy_writes_reverse_in_place_and_clears_full_diagonal<br>tests/flows/world/test_nation_acceptance.gd::test_ordered_pairs_read_earlier_relation_updates |  |
| ACC-M08-NATION-C17 | 分派比较整字节：带封锁/同盟高位(0x14/0x11/0x21)不匹配1/4，不取R50、不转让 | 1,4 | covered | tests/flows/world/test_nation_acceptance.gd::test_blockade_high_flag_status_does_not_dispatch_transfer |  |
| ACC-M08-NATION-C18 | 状态==4转让阈值：对方利润0→50，否则min_u16(50,trunc_s32(10*own/other))，R50<阈值 | 2 | not_applicable | — | classify 的码4只出现在 s=1（封锁位0x10）列，写回后整字节恒为0x14，正常与可加载存档域均无法得到整字节4；不可达分支无法以行为测试覆盖。 |
| ACC-M08-NATION-C19 | 转让：港99→0扫描首个控制者==b且非b首都；Support[a]=80+R10，其余不归一化；控制者low3写a；nation[a].event_port[a]=港；无候选不取随机；写入被拒不改状态无事件 | 1,3,4 | covered | tests/flows/test_nation_service.gd::test_rejected_support_transfer_keeps_owner_event_port_and_no_event<br>tests/flows/test_nation_service.gd::test_transfer_highest_noncapital_keeps_other_shares_and_own_event_index |  |
| ACC-M08-NATION-C20 | 转让后的下一午夜：按未归一化Support升序重同步，b份额仍≥75时改回b | 3,5 | covered | tests/flows/world/test_nation_acceptance.gd::test_transfer_is_resynchronized_from_unnormalized_support_at_midnight |  |
| ACC-M08-NATION-C21 | 午夜归属：港升序×国家升序重读控制者；≥75且不同→设；<75且为当前→中立6；多个≥75末国胜；设控制者时港号>41且商业<150置bit08；归属变更不取随机 | 1,2,4 | covered | tests/flows/test_nation_service.gd::test_daily_ownership_last_support_wins_and_prices_only_on_recovery<br>tests/flows/world/test_nation_acceptance.gd::test_midnight_owner_thresholds_bit08_and_recovery_rates |  |
| ACC-M08-NATION-C22 | 恢复：bit08且商业≥150清位，10类行情+=min(100-rate,R5+10)，每个恢复港按港序10次R5 | 2,3,4 | covered | tests/flows/test_nation_service.gd::test_daily_ownership_last_support_wins_and_prices_only_on_recovery<br>tests/flows/world/test_nation_acceptance.gd::test_midnight_owner_thresholds_bit08_and_recovery_rates |  |
| ACC-M08-NATION-C23 | 午夜倒计时：港口+23订单天数FF豁免否则-=min(cur,1)；30女侍/调查计数FF/0豁免否则-1 | 2 | covered | tests/flows/test_nation_service.gd::test_bank_write_boundaries_and_chinese_investigation_counter<br>tests/flows/test_nation_service.gd::test_daily_ownership_last_support_wins_and_prices_only_on_recovery |  |
| ACC-M08-NATION-C24 | 月度经济：投资累计/300提交后两项清零（含余数），Economy/Industry=min(1000,·)；1000次R5行情漂移；银行负数拆分；许可证按旧月季节清 | 2,3,4 | covered | tests/flows/test_nation_service.gd::test_monthly_ports_discard_remainder_bank_floor_and_old_season_permits |  |
| ACC-M08-NATION-C25 | 国家利润：区域工业门与连续链、选中港商业×2、u16累加、存储按s16消费；海盗=六国s16和/6 | 2 | covered | tests/flows/test_nation_service.gd::test_profit_weight_and_signed_pirate_mean_store_as_unsigned_words<br>tests/unit/test_nation_profit.gd::test_region_gate_weight_and_unsigned_word_sum |  |
| ACC-M08-NATION-C26 | 利润聚合遇坏国家号/区域号越界 | 2 | blocked | — | 原版坏索引越界写入位置未研究（NR-M3E-02），#152 第四节 TODO(needs-research)。 |
| ACC-M08-NATION-C27 | 援助：友好度<70清+5/+6/+8且+7=FF；70..129保留；≥130用P=rank*profit：+5/+6先u8回绕再min100，+7=min(7,P/4000)，+8=u8(old+min(10,P/4000)) | 2,3 | covered | tests/unit/test_nation_math.gd::test_chinese_aid_byte_wrap_before_caps_and_signed_profit |  |
| ACC-M08-NATION-C28 | 三类补船预算与tier全读国家0利润P0：商船P0/50+5，护航/航海P0/75+5，tier=min(P0/500,2)；国家1..6重新得同一预算 | 2,3 | covered | tests/flows/test_nation_rebuild.gd::test_merchant_budget_is_per_nation_p0_and_active_only_visits_first_slot<br>tests/flows/test_nation_rebuild.gd::test_tables_match_locked_chinese_oracle<br>tests/flows/world/test_nation_acceptance.gd::test_refill_tier_boundaries_follow_country_zero_profit |  |
| ACC-M08-NATION-C29 | 补船槽序：缺失槽R3型号再R3炮；商船1..4/护航5..6按新填扣预算；航海7..9先减再按舰队减；活跃舰队访问首槽后break；护航基30h；炮型商船4+R3否则1+R3 | 1,3,4 | covered | tests/flows/test_nation_rebuild.gd::test_merchant_budget_is_per_nation_p0_and_active_only_visits_first_slot<br>tests/flows/test_nation_rebuild.gd::test_voyager_decrements_per_fleet_and_convoy_uses_hex30_base |  |
| ACC-M08-NATION-C30 | 实力刷新u8(trunc((参与耐久和+4)/5))；和为0清active；BYTE投影为0但和非0不清 | 2,3 | covered | tests/flows/world/test_nation_acceptance.gd::test_strength_refresh_byte_projection_and_zero_sum |  |
| ACC-M08-NATION-C31 | 负P0导致tier<0读表前内存 | 2,6 | blocked | — | 原版负tier读取补船表前邻接内存的结果未研究（NR-M3E-02），#152 第四节 TODO(needs-research)。 |
| ACC-M08-NATION-C32 | 重启门：仅非活跃原版舰队、位置0除外；旗舰计数只有0/10，R2+4门对活跃旗舰必过、缺失/非活跃必拒；R2选复用或新建且无回退 | 1,4 | covered | tests/flows/test_nation_rebuild.gd::test_relaunch_first_flagship_gate_reuse_and_no_fallback |  |
| ACC-M08-NATION-C33 | 重启候选分支：海盗复用首个fleetFF、性格&3≥2、在用（不看国籍）；海盗新建R6国籍+性格2；国家新建R2性格；无候选保持非活跃 | 1,4 | covered | tests/flows/world/test_nation_acceptance.gd::test_relaunch_pirate_reuse_new_branches_and_written_fields |  |
| ACC-M08-NATION-C34 | 重启写回：提督舰队/港FF/职务1；首都坐标与母港；objective0回港；treasury=trunc(profit/10)+1+R3；货物FF/0；4道具FF；延迟R10+5；标志31；实力刷新 | 3 | covered | tests/flows/test_nation_rebuild.gd::test_relaunch_first_flagship_gate_reuse_and_no_fallback<br>tests/flows/world/test_nation_acceptance.gd::test_relaunch_pirate_reuse_new_branches_and_written_fields |  |
| ACC-M08-NATION-C35 | 通用再生：姓名R16,R16；年龄R16+20；8属性R35+60；航海/战斗min100(max(R5+8,old+R4+2))；性格R16*16+低位；技能R16；国籍\|20；头像R3FFF\|C000；抽取次序 | 2,4,6 | covered | tests/flows/test_nation_personnel.gd::test_regeneration_independent_draw_order_and_save_roundtrip |  |
| ACC-M08-NATION-C36 | 重名检查：两半同时与其他119人（含未用记录）重复则两半一起重抽，不清post | 1,4 | covered | tests/flows/test_nation_personnel.gd::test_duplicate_unused_name_retries_both_halves_and_keeps_post |  |
| ACC-M08-NATION-C37 | NAME目录缺失/损坏：再生拒绝且不取随机不写；月结只跳过再生并每会话一次诊断，后续移动照常 | 1,6 | covered | tests/flows/test_nation_personnel.gd::test_missing_name_catalog_has_no_random_or_write<br>tests/flows/test_nation_personnel.gd::test_missing_names_diagnoses_once_per_world_session<br>tests/flows/test_nation_personnel.gd::test_missing_names_skips_only_regeneration_and_keeps_later_movement |  |
| ACC-M08-NATION-C38 | 月度自由人员：未用者R3==0→R3性格、R6国籍、再生、R42港、fleetFF；在港失业非40者R3==0移动R5-2并夹0..96；港FF不进门 | 2,4 | covered | tests/flows/test_nation_personnel.gd::test_monthly_uses_fleet_flag_not_post_and_personality_before_nation<br>tests/flows/world/test_nation_acceptance.gd::test_unemployed_move_clips_to_port_96 |  |
| ACC-M08-NATION-C39 | 对手成长：0..5再60（60迭代读写6号等级、属性加给60）；跳过当前主角；航海落后→player+R2+1；战斗落后→old+trunc(差/2)+R2+1；每级统率R3再航海/战斗属性R5封100；等级BYTE不封100 | 2,3,4 | covered | tests/unit/test_nation_growth.gd::test_byte_wrap_and_sailor60_pointer_split<br>tests/unit/test_nation_growth.gd::test_catchup_above100_and_full_attribute_draws |  |
| ACC-M08-NATION-C40 | 对手补船资格：0..5舰队<70；其他需在用20、性格04、职务1、舰队<70且非国家商船位置<5；海盗位置允许；扩展舰队槽不进入 | 1,6 | covered | tests/flows/test_nation_rebuild.gd::test_rival_roles_cover_original_groups_and_reject_extensions |  |
| ACC-M08-NATION-C41 | 强弱门：对手实力≥玩家时R3==0跳过、1/2继续（DOS 1DF1E JNZ）；弱者不取该R3 | 4 | covered | tests/flows/test_nation_rebuild.gd::test_rival_strength_gate_and_first_inactive_slot<br>tests/flows/world/test_nation_acceptance.gd::test_weaker_rival_has_no_gate_draw_and_replace_slot_priority |  |
| ACC-M08-NATION-C42 | 替换槽与模板：首个非活跃槽或最小实例ID活跃槽（平分取首）；类别0..2本身、3/4→0、5→3，其他末位7..9→2否则1；模板49+nibble(A886[类],4*floor(rank/5))；炮R3+1 | 2,3 | covered | tests/flows/test_nation_rebuild.gd::test_rival_strength_gate_and_first_inactive_slot<br>tests/flows/test_nation_rebuild.gd::test_tables_match_locked_chinese_oracle<br>tests/flows/world/test_nation_acceptance.gd::test_weaker_rival_has_no_gate_draw_and_replace_slot_priority |  |
| ACC-M08-NATION-C43 | 月结后存档读档再继续下一月，与不存档继续逐字段一致（含RNG种子） | 7 | covered | tests/flows/world/test_nation_acceptance.gd::test_month_chain_save_load_continues_identically |  |
| ACC-M08-NATION-C44 | 月结步骤间中断（读档/替换状态）与半结算存档继续 | 1,7 | blocked | — | NR-M3E-09：未宣称半结算状态可安全保存继续，原版对应语义未研究；#152 第四节。 |
| ACC-M08-NATION-C45 | 宿主计时：国家/港口周期没有宿主等待或动画 | 5 | not_applicable | — | 国家月结与午夜港口步骤全部同步执行、无UI等待，不存在独立于模拟时间的宿主计时语义。 |
| ACC-M08-NATION-C46 | 国家情报查询：与归属共享同一状态，数组返回副本，不取随机 | 3,4 | covered | tests/flows/test_nation_service.gd::test_ownership_and_info_share_live_state_but_query_copies_arrays<br>tests/flows/test_world_weather.gd::test_nation_queries_are_live_and_missing_writers_skip_month_without_rng |  |
| ACC-M08-NATION-C47 | 国家情报窗口与世界地图的文案外键、中文地址与英文差异 | 6 | blocked | — | 表现层国家情报窗口/世界地图未实现，见 #152 第二节（世界地图、国家情报窗口）。 |
| ACC-M08-NATION-C48 | 世界写入器边界：港口补丁、人物、舰船描述符、提督、银行写入越域整体拒绝不改状态；合法极值存档往返 | 1,3,7 | covered | tests/flows/test_nation_service.gd::test_bank_write_boundaries_and_chinese_investigation_counter<br>tests/flows/test_nation_service.gd::test_rejected_support_transfer_keeps_owner_event_port_and_no_event<br>tests/unit/test_nation_growth.gd::test_level_schema_byte_and_reject_outside_atomically<br>tests/unit/test_world_port_writes.gd::test_world_port_patch_uses_schema_bounds_and_copies_arrays<br>tests/unit/test_world_rebuild_writes.gd::test_descriptor_and_admiral_writes_keep_identity_and_validate_before_mutation<br>tests/unit/test_world_rebuild_writes.gd::test_npc_fill_reuses_template_without_dynamic_instance_or_inventory<br>tests/unit/test_world_rebuild_writes.gd::test_regeneration_writer_checks_whole_person_and_references |  |

## ACC-M08-NPC

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M08-NPC-C01 | 任务分配港口类：0/9→基准港、1/2→国家+04目的港、3/7保留selector参数与航路，均不取随机 | 1,3,4 | covered | tests/flows/world/test_npc_acceptance.gd::test_assignment_port_modes_home_merchant_and_three_seven_keep_course |  |
| ACC-M08-NPC-C02 | 任务分配舰队类：4主角；8本国*10+1+R4；5/6按策略3/7主角、4/8爵位>2取R5否则1+R4、5取+5+R2、6取61+R9；目标国7替换为主角国 | 1,2,3,4 | covered | tests/flows/world/test_npc_acceptance.gd::test_assignment_fleet_arguments_follow_strategy_rank_and_target_nation_seven |  |
| ACC-M08-NPC-C03 | 首都出击selector：仅argument==首都才取9策略×末位类别半字节（1..4取>>8，0/5/6取>>4，7..9取低4位），否则0；越界策略返回0 | 1,2,6 | covered | tests/flows/world/test_npc_acceptance.gd::test_capital_sortie_selector_nibbles_for_nine_strategies_and_non_capital_zero<br>tests/flows/world/test_npc_acceptance.gd::test_loaded_chinese_selector_words_match_research_table |  |
| ACC-M08-NPC-C04 | 类别限流：1..4至多2、5..6与7..9各1；计入非停港的已败舰队与在海调用者；故事40与海盗绕过；港口helper豁免mode0；失败写0/基准港/等待5且保留航路 | 1,2,3 | covered | tests/flows/test_npc.gd::test_class_guard_counts_inactive_and_slot_zero_belongs_to_five_six_group<br>tests/flows/world/test_npc_acceptance.gd::test_class_guard_failure_writes_home_delay_five_and_keeps_course<br>tests/flows/world/test_npc_acceptance.gd::test_class_guard_limits_counts_and_story_or_pirate_bypass<br>tests/unit/test_reference_sentinels.gd::test_empty_target_admiral_does_not_change_dispatcher_before_class_guard |  |
| ACC-M08-NPC-C05 | 抵港：坐标对齐、写30位、R8+8后立即停港处理；0/1/2同次减为7..14，9保持8..15，3清停港位且不写分派组 | 1,2,3,4,5 | covered | tests/flows/test_npc.gd::test_arrival_snaps_to_port_then_consumes_r8_and_immediately_counts_wait<br>tests/flows/world/test_npc_acceptance.gd::test_arrival_upper_bound_r8_seven_and_mode_specific_wait_and_dock_bits |  |
| ACC-M08-NPC-C06 | 抵港等待可同日多消费：海上tick0近循环先处理停港再做区域门，远处日槽再处理一次；玩家在港时近窗日槽单次；mode9不减 | 1,3,5 | covered | tests/flows/test_npc.gd::test_daily_near_at_sea_skips_but_in_city_runs_wait<br>tests/flows/test_npc.gd::test_docked_wait_updates_only_tick_zero_even_outside_window_and_mode_nine_never_decrements<br>tests/flows/world/test_npc_acceptance.gd::test_offscreen_docked_wait_decrements_at_tick_zero_and_again_in_daily_slot |  |
| ACC-M08-NPC-C07 | 等待归零整备：有货时10行情各R3（货类再-2）下限0；10槽耐久复制上限；4道具槽R2/R4/R6/R8逐级门遇非0即停；现金trunc(s16利润/10)+1+R3；清货后选objective再取argument随机 | 1,2,3,4 | covered | tests/flows/test_npc_business.gd::test_turnaround_zero_quantity_still_adjusts_ten_rates_then_item_gate_chain<br>tests/flows/world/test_npc_acceptance.gd::test_turnaround_repairs_all_slots_floors_rates_and_truncates_negative_profit<br>tests/flows/world/test_npc_acceptance.gd::test_turnaround_then_selector_then_argument_random_order<br>tests/flows/world/test_npc_acceptance.gd::test_turnaround_without_goods_skips_rates_and_item_gate_stops_at_first_nonzero |  |
| ACC-M08-NPC-C08 | 停港投资：floor(C/2)*100投入低发展账户（相等先工业）封50000、满额仍扣半；支持度增益min_u16(100-旧,floor(u16(6*余)/10))，他国按升序循环扣减至min(增益,总和)；海盗别名首个行情字节 | 1,2,3 | covered | tests/flows/test_npc_business.gd::test_investment_only_one_account_equal_prefers_industry_and_deducts_even_both_full<br>tests/flows/test_npc_business.gd::test_pirate_gain_precedes_debit_cap_and_preserves_word_byte_width<br>tests/flows/test_npc_business.gd::test_pirate_investment_uses_market_rate_alias_and_deducts_all_six_supports |  |
| ACC-M08-NPC-C09 | 停港交易：货物10+R16，价格signed32 base*(rate+50)/100，预算u32 100*C，数量取商低WORD后min 1000，扣款按低32除-100取AX加到u16现金，行情+min(100-rate,3+R3) | 1,2,4 | covered | tests/flows/test_npc_business.gd::test_chinese_trade_oracle_signed_prices_low_quotient_and_unsigned_rate_room<br>tests/flows/test_npc_business.gd::test_trade_uses_sell_price_quantity_low_word_and_post_purchase_rate |  |
| ACC-M08-NPC-C10 | 停港分派：先写共享分派组（含mode9裸RET）；首都参数或mode1现金<2直接返航不营业；缺写者服务边界不伪造随机 | 1,3,4,6 | covered | tests/flows/test_npc.gd::test_daily_leaving_no_business_port_moves_home_on_same_day<br>tests/flows/test_npc.gd::test_wd2_missing_writers_has_no_fake_random_and_empty_business_tail_returns_home<br>tests/flows/test_npc_business.gd::test_port_context_updates_on_mode_nine_and_wait_but_unknown_writer_does_not_roll |  |
| ACC-M08-NPC-C11 | 追击验证与放弃：目标人物非active20或无舰队即返航；近处每次刷新、远处R4==0刷新（含mode10）；停港目标等待>0不取随机返航；每日放弃末位≤6取R15否则R30，人格20加倍 | 1,2,3,4 | covered | tests/flows/test_npc.gd::test_pursuit_inside_does_not_roll_outside_rolls_and_target_wait_returns_home_without_roll<br>tests/flows/world/test_npc_acceptance.gd::test_daily_give_up_bounds_by_position_and_personality_twenty<br>tests/flows/world/test_npc_acceptance.gd::test_pursuit_invalid_target_redirects_home_and_mode_ten_refreshes |  |
| ACC-M08-NPC-C12 | 反应资格：仅海盗槽>60或末位5..9反应；故事40整体跳过；槽60与末位1..4不反应 | 1,2 | covered | tests/flows/world/test_npc_acceptance.gd::test_reaction_only_pirates_above_sixty_or_positions_five_to_nine_and_story_skips |  |
| ACC-M08-NPC-C13 | 守卫反应：mode8/9在tick%12==0升序扫描全部70舰队中攻击本组的5..7追击者；人格80需R2==0；末位≤6改5否则6；不break，后续候选可覆盖或触发限流复位 | 1,3,4,5 | covered | tests/flows/world/test_npc_acceptance.gd::test_guard_scan_every_twelfth_tick_ascending_without_break<br>tests/flows/world/test_npc_acceptance.gd::test_national_guard_second_candidate_hits_class_guard_and_resets |  |
| ACC-M08-NPC-C14 | 海盗本地目标：ID>60且mode4在近窗时R2/R3门，候选0..59中末位1..4或玩家舰队，爵位0时排除主角，R(count)选取后改mode5 | 1,3,4 | blocked | — | 本地目标挑选合同只见于 docs/parallel/npc-world-handoffs.md 的 Windows 地址研究，不在 exports/world-simulation/dos-v1/effective-contracts.json 的 17 条 DOS 合同内；DOS 中文版等价性未证（#152 M3 收尾汇总）。现有测试按 Windows 合同通过，仅作参考。 |
| ACC-M08-NPC-C15 | 海盗本地目标候选为空：原R(0)返回0并读取共享列表陈旧首项 | 1,4 | blocked | — | 原版R(0)+共享4703F0陈旧word属异常域且正常可达性未证（TODO(needs-research)，npc_reaction_rules.gd），共享列表另有人物菜单写者，无法构造原值；待#152研究缺口条目。 |
| ACC-M08-NPC-C16 | 近远调度：逐tick 0..69跳过玩家与inactive，tick0停港先于区域门；近处mode4仅比玩家坐标→5，5..7需active且50清；日槽玩家在海且舰队在72×72窗内写路点位返回；遭遇路径当天不移动；目标在近窗不远程结算 | 1,3,4,5 | covered | tests/flows/test_npc.gd::test_daily_near_sets_waypoint_bit_without_random_or_navigation<br>tests/flows/test_npc.gd::test_far_encounter_skips_move_and_all_battle_random<br>tests/flows/test_npc.gd::test_inactive_pursuit_target_returns_home_in_near_and_far_contact<br>tests/flows/test_npc.gd::test_near_mode_four_checks_player_coordinates_without_eligibility_gate<br>tests/flows/test_npc.gd::test_null_combat_near_encounter_keeps_detection_writes_and_skips_move<br>tests/flows/test_npc_auto_battle.gd::test_daily_npc_dispatch_passes_extension_stream_through_encounter<br>tests/flows/world/test_npc_acceptance.gd::test_daily_target_inside_window_does_not_exchange_or_move<br>tests/unit/test_npc.gd::test_npc_window_is_three_blocks_not_centered_distance |  |
| ACC-M08-NPC-C17 | 远处接触：mode4按0..59升序取首个active、50清、同24×24块且强度严格更低者，所有末位均可（原OR条件），只写mode5不写argument；5..7沿用既有目标不要求更弱，失活目标返航 | 1,2,3 | covered | tests/flows/test_npc.gd::test_far_encounter_skips_move_and_all_battle_random<br>tests/flows/test_npc.gd::test_inactive_pursuit_target_returns_home_in_near_and_far_contact<br>tests/flows/world/test_npc_acceptance.gd::test_far_contact_first_weaker_same_block_any_position_writes_mode_only |  |
| ACC-M08-NPC-C18 | 交战门：入口快照双方u8强度//10后才判tick18..53；远处玩家目标退出；远处NPC目标R150<航海术逃走（相等不逃），非mode7返航；近处玩家爵位0且非故事40返航；非mode7在目标40/inactive/停港门之前先返航 | 1,2,4,5 | covered | tests/flows/test_npc.gd::test_exchange_rank_zero_home_only_in_18_to_53_and_without_story40<br>tests/flows/test_npc.gd::test_remote_player_contact_does_not_enter_combat_or_diagnose_it<br>tests/flows/test_npc_auto_battle.gd::test_remote_escape_and_story_gate_preserve_order_and_no_presentation<br>tests/flows/world/test_npc_acceptance.gd::test_remote_escape_is_strict_less_than_seamanship_and_mode_seven_stays |  |
| ACC-M08-NPC-C19 | 近处玩家目标转MOD10玩家海战，战后存活普通攻击者R3==0返航 | 1,4 | covered | tests/flows/test_npc_post_battle.gd::test_post_battle_return_skips_story40_mode7_inactive_and_non_ok<br>tests/flows/test_npc_post_battle.gd::test_surviving_attacker_returns_home_when_post_battle_r3_is_zero |  |
| ACC-M08-NPC-C20 | 自动战伤害：双向使用入口预算，槽9..0倒序仅参与船；预算<耐久则扣后停，否则扣预算并清10（相等沉船、0预算0耐久也沉）；不清耐久/船员/实例；反向不掠夺；目标被毁不取消反击 | 1,2,3 | covered | tests/flows/test_npc_auto_battle.gd::test_descending_slots_repeated_loot_and_non_generic_retirement_rng<br>tests/flows/test_npc_auto_battle.gd::test_entry_budget_counterattack_survives_retirement_and_alias_uses_cached_country<br>tests/flows/test_npc_auto_battle.gd::test_reverse_damage_has_no_loot_and_zero_budget_zero_durability_sinks |  |
| ACC-M08-NPC-C21 | 退场：强度u8((和+4)//5)，和0清active；人物role0/fleetFF；通用人像或R10==0→portFF并清active20，否则port=R42保留active；最后舰队船长FF；不释放船实例 | 1,2,3,4 | covered | tests/flows/test_npc_auto_battle.gd::test_descending_slots_repeated_loot_and_non_generic_retirement_rng<br>tests/flows/test_npc_auto_battle.gd::test_entry_budget_counterattack_survives_retirement_and_alias_uses_cached_country<br>tests/flows/world/test_npc_acceptance.gd::test_retire_r10_zero_clears_port_and_active_and_keeps_ship_instances |  |
| ACC-M08-NPC-C22 | 掠夺：每沉一目标船 q=trunc(s16货/5) 扣足、攻击方加min_u16(q,u16(1000-货))，货种无条件覆盖；钱u16/5扣足、加min_u16(钱,60000-钱)；溢出消失，重复沉船用扣后余额 | 1,2,3,6 | covered | tests/flows/test_npc_auto_battle.gd::test_chinese_loot_oracle_unsigned_room_and_negative_cargo<br>tests/flows/test_npc_auto_battle.gd::test_descending_slots_repeated_loot_and_non_generic_retirement_rng<br>tests/flows/test_npc_auto_battle.gd::test_entry_budget_counterattack_survives_retirement_and_alias_uses_cached_country |  |
| ACC-M08-NPC-C23 | 外交：a取共享分派组、b退场后重读；a<6减N(a)[b] min(旧,R2+2)，b<6复制；a>=6且b<6独立减N(b)[a]；仅0或1次R2；退场b=25别名下一国+04 | 1,2,3,4 | covered | tests/flows/test_npc_auto_battle.gd::test_descending_slots_repeated_loot_and_non_generic_retirement_rng<br>tests/flows/test_npc_auto_battle.gd::test_entry_budget_counterattack_survives_retirement_and_alias_uses_cached_country<br>tests/flows/world/test_npc_acceptance.gd::test_diplomacy_copy_independent_and_floor_by_context_and_target_group |  |
| ACC-M08-NPC-C24 | 外交上下文异常：C1F8未初始化/读档后的值，以及b=25别名得到无港号 | 3,7 | blocked | — | 原全局C1F8初值与读档后取值未核，且现代存档不含该字段（不改SAVE_VERSION）；b25别名产生无港号时缺原BYTE表示（TODO(needs-research)，npc_auto_battle.gd），待#152研究缺口条目。 |
| ACC-M08-NPC-C25 | NPC导航图：nearest含622的倒序扫描、发现序成本标号图（非全局最短）、四节点缓存填充不推进游标、同最近节点捷径 | 1,2,3,6 | covered | tests/unit/test_npc.gd::test_graph_uses_first_discovery_not_shortest_path_and_reverse_tie_order<br>tests/unit/test_npc.gd::test_same_nearest_node_shortcut_checks_source_and_preserves_cache_flags<br>tests/unit/test_npc_oracle.gd::test_all_ten_thousand_research_routes_match_loaded_chinese_graph<br>tests/unit/test_npc_oracle.gd::test_four_slot_cache_does_not_advance_cursor_while_filling_and_retains_exact_target<br>tools/tests/test_world.py::test_all_graph_nodes_bound_and_x_activity_bit_is_not_coordinate<br>tools/tests/test_world.py::test_graph_rejects_version_span_index_or_semantic_relabeling |  |
| ACC-M08-NPC-C26 | NPC局部导航：72×72洪泛与临时路点（含原死锁/同点缺陷）、越窗移动保留无符号分数、远处边界插值、Y长轴步进种子 | 1,2,3 | covered | tests/flows/test_npc.gd::test_y_major_heading_keeps_original_x_seed_in_all_quadrants<br>tests/unit/test_npc.gd::test_far_border_uses_ordered_low_word_interpolation_and_preserves_offset_71<br>tests/unit/test_npc.gd::test_flood_source_is_allowed_before_two_by_two_gate_and_same_point_bug<br>tests/unit/test_npc.gd::test_npc_crosses_simulation_window_without_collision_and_keeps_unsigned_fraction<br>tests/unit/test_npc.gd::test_waypoint_compression_turns_once_and_one_step_does_not_extend_turn |  |
| ACC-M08-NPC-C27 | NPC速度：风表×风帆×风速/150 s16积后字节截断，航海等级加成封30，×航海术/75封40，逆风3..5×操舵/100；船队最慢且下限2；顺流±45°加、逆流135°减；无风无桨船为0；不用玩家负载/船员 | 1,2 | covered | tests/flows/world/test_npc_acceptance.gd::test_npc_speed_floor_two_caps_and_current_adjustments<br>tests/unit/test_npc.gd::test_npc_speed_has_no_player_cargo_or_crew_factors_and_calm_gate |  |
| ACC-M08-NPC-C28 | 随机流：原70舰队用main，扩展舰队（槽>=70）全部走ext，不触碰main种子 | 4,6 | covered | tests/flows/test_npc_auto_battle.gd::test_daily_npc_dispatch_passes_extension_stream_through_encounter<br>tests/flows/test_npc_auto_battle.gd::test_extension_encounter_uses_ext_stream_without_touching_main |  |
| ACC-M08-NPC-C29 | 存读档：停港等待、任务、航路缓存、道具与现金往返后继续处理结果逐字段一致 | 3,7 | covered | tests/flows/world/test_npc_acceptance.gd::test_save_load_mid_wait_and_route_state_continues_identically |  |
| ACC-M08-NPC-C30 | 初态：中文70舰队记录槽0..69唯一、任务在0..10域、提督人物回链所属舰队 | 2,3,6 | covered | tests/flows/world/test_npc_acceptance.gd::test_real_initial_seventy_fleets_have_unique_slots_and_admiral_backlinks |  |
| ACC-M08-NPC-C31 | 守卫反应人格80清除时的R(1)是否推进main种子 | 4 | blocked | — | DOS合同只写“else always”，未说明R(1)是否调用/推进种子；Windows研究npc-world-handoffs.md称R(1)不耗种子，不能跨版本套用（REQ版本边界），待#152研究缺口条目核DOS原指令。 |
| ACC-M08-NPC-C32 | 脚本追击mode10与对话替换mode11的生产者与写回 | 1,3 | blocked | — | 场景对舰队和flag40的写入属外部producer接口（MOD08:NPC:BOUNDARY:SCRIPT，剧情MOD09），未重新研究；mode11只临时替换不写回，需剧情对话接入后验收（#152）。 |
| ACC-M08-NPC-C33 | 宿主计时：NPC调度只由模拟tick/日槽驱动，不读宿主计时 | 5 | not_applicable | — | time_semantics规定MOD04拥有模拟时序、MOD13宿主计时只属表现；NPC规则层无宿主计时入口，无可测项。 |
| ACC-M08-NPC-C34 | 文案外键：NPC任务/自动战/经营不产生文案 | 6 | not_applicable | — | 本族规则不发出text_id或UI事件（npc_auto_battle.gd不构造玩家BattleSession、不发UI事件），文案外键维度不适用。 |
| ACC-M08-NPC-C35 | 交易价格为0：原版signed除法除零 | 1,2 | blocked | — | 原版除零行为不可定义（TODO(needs-research)，npc_business.gd），属MOD08:NPC:BOUNDARY:CORRUPT异常域，待#152研究缺口条目。 |
| ACC-M08-NPC-C36 | 损坏输入：越界ID/selector4..7/负现金或货量/资源分配失败 | 2,6 | blocked | — | 研究归为abnormal_or_platform，仅要求保留原宽度、无正常业务合同；现代对越界的诊断策略未经用户确认（#152）。 |

## ACC-M08-WEATHER

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M08-WEATHER-C01 | 风流区域floor(y/72)*30+floor(x/72)；月索引3..8取夏表、其余冬表，洋流恒取current；越界坐标/月份拒绝 | 2,6 | covered | tests/data/test_world_content.gd::test_weather_region_grid_season_boundaries_and_readonly_query |  |
| ACC-M08-WEATHER-C02 | 风表450区×3段与MONSTER 30非零+10零记录、初始10槽的来源绑定；缺行/重复/越字节/错段一律拒绝且不替换已载值 | 2,6 | covered | tests/data/test_world_content.gd::test_event_queue_rejects_corruption_without_replacing_loaded_values<br>tests/data/test_world_content.gd::test_generated_weather_matches_full_original_region_domain_when_available<br>tests/data/test_world_content.gd::test_weather_loader_rejects_duplicate_ids_partial_tables_and_invalid_bytes<br>tools/tests/test_world.py::test_event_queue_binds_both_sources_and_preserves_full_range<br>tools/tests/test_world.py::test_event_queue_rejects_unbound_or_misdescribed_record<br>tools/tests/test_world.py::test_regions_bound_to_all_three_source_segments<br>tools/tests/test_world.py::test_reject_region_relabeling_or_partial_coverage<br>tools/tests/test_world.py::test_wrong_windcur_span_rejected |  |
| ACC-M08-WEATHER-C03 | 无异常时普通风变化依次R2/R3/R5：速度min(7,低3+R2)、方向(基向+(R3-1)*floor(R5/4))mod8，保存风高位C0清零 | 2,4 | covered | tests/flows/world/test_weather_acceptance.gd::test_wind_update_varies_only_without_anomaly_and_copies_region_bits_when_active<br>tests/unit/test_weather.gd::test_wind_variation_order_clamp_and_direction_wrap |  |
| ACC-M08-WEATHER-C04 | 异常期间风更新不抽变化随机，保存风低3F不变、高位取区域原始字节C0，洋流取当前区域原始字节 | 3,4 | covered | tests/flows/world/test_weather_acceptance.gd::test_wind_update_varies_only_without_anomaly_and_copies_region_bits_when_active |  |
| ACC-M08-WEATHER-C05 | 在港：风更新仍刷新载荷但清异常低F，不抽随机，不改疾病位 | 1,3,4 | covered | tests/flows/test_world_weather.gd::test_port_clears_only_anomaly_and_wind_calls_preserve_disease_flags |  |
| ACC-M08-WEATHER-C06 | 准入门：原始风80先于任何随机；R155>Luck+50；R11>活动船平均船首像；空活动舰队DIV0保留已发生的两次抽取 | 1,2,4 | covered | tests/unit/test_weather.gd::test_admission_eligibility_short_circuits_and_empty_fleet_draw_order |  |
| ACC-M08-WEATHER-C07 | 准入Luck取主角与全名册岗位3/5（大副、航海长）的最大值，不只取最后一人 | 1,4 | covered | tests/flows/test_world_weather.gd::test_admission_luck_uses_all_roster_mates_and_navigators_not_only_last |  |
| ACC-M08-WEATHER-C08 | 失踪船扫描（原始风40）在类型抽签前：槽升序非主角船长各R100，具名船长抽但不失踪，首个失踪即停 | 1,3,4 | covered | tests/flows/test_world_weather.gd::test_missing_ship_scans_slots_and_draws_for_named_before_generic_loss |  |
| ACC-M08-WEATHER-C09 | 失踪船提示正文编号与实参（原版用槽号作实例ID） | 6 | blocked | — | 发布的weather-select span止于1EAD2，1EA3D提示正文的文案编号未包含在研究包；core以world.missing_ship_text_pending诊断并发中性事件（world_weather_flow.gd TODO(needs-research)），待研究补证。 |
| ACC-M08-WEATHER-C10 | 类型选择：C0高位40暴风R7+3>=速度先于香油门、80无风R6>=速度、C0雾R10==0后再R6；00无处理器不抽 | 1,2,4 | covered | tests/unit/test_weather.gd::test_type_gate_rolls_before_balm_and_fog_has_conditional_second_draw |  |
| ACC-M08-WEATHER-C11 | 准入只置40预告不施效，效果等下一次检查；固定种子LCG逐步算例R155/R11/R7 | 3,4,5 | covered | tests/flows/test_world_weather.gd::test_fixed_seed_admission_only_sets_pending_and_effect_waits_next_check |  |
| ACC-M08-WEATHER-C12 | 预警官取名册最后的大副/航海长、直觉高者，平手取航海长；有官R100<=直觉才提示，无官不抽 | 1,4 | covered | tests/flows/test_world_weather.gd::test_admission_warning_tie_chooses_navigator_and_no_officer_skips_r100 |  |
| ACC-M08-WEATHER-C13 | 公告：下次检查先提示352/354/356，清40置80后才施效；公告守卫阻止本次结束抽取 | 1,3 | covered | tests/flows/test_world_weather.gd::test_pending_announcement_precedes_damage_and_blocks_expiry_draw |  |
| ACC-M08-WEATHER-C14 | 公告/结束/失船提示的通用发言者8F64优先级与粗鲁(+1)变体 | 6 | covered | tests/flows/test_world_weather.gd::test_advisor_message_pairs_and_fixed_lines<br>tests/flows/test_world_weather.gd::test_announcement_uses_speaker_alternate_variant |  |
| ACC-M08-WEATHER-C15 | 结束矩阵：暴风R8/雾R30且0或保存风80清除才结束(360/364)，无风R20==0且原始风低3非0才结束(362)并总清速度；已公告不抽；低F为0不抽 | 1,2,4 | covered | tests/flows/world/test_weather_acceptance.gd::test_expiry_matrix_guards_region_bit_and_calm_raw_speed_for_all_three_kinds<br>tests/unit/test_weather.gd::test_expiry_announced_guard_and_no_wind_ending_still_zeroes_speed |  |
| ACC-M08-WEATHER-C16 | 结束后同一风更新立即重新进入准入；上岸位18跳过暴风伤害与强度循环但保留结束抽取 | 1,4 | covered | tests/flows/test_world_weather.gd::test_ashore_skips_damage_but_keeps_storm_expiry |  |
| ACC-M08-WEATHER-C17 | 暴风伤害整数阶段：n=trunc((100-航海)/(floor(等级/5)+3))+1，min_unsigned(10,n)+R2，未保护×5；最大耐久max_u16(型号/4,旧-1)存BYTE（0-1→255） | 2 | covered | tests/unit/test_weather.gd::test_storm_damage_integer_stages_and_unsigned_maximum_underflow |  |
| ACC-M08-WEATHER-C18 | 暴风保护读船实例标志（中文实例+10:40，英文+12:40），每艘活动船恰一次R2 | 4,6 | covered | tests/flows/world/test_weather_acceptance.gd::test_storm_protection_reads_ship_instance_flag_and_draws_once_per_ship |  |
| ACC-M08-WEATHER-C19 | 主角船沉没：提示1031、结束状态0x18并提前返回，跳过后续船、强度刷新与结束抽取；航行在请求输入前停止 | 1,3,4 | covered | tests/flows/test_world_weather.gd::test_environment_fatal_stops_voyage_before_requesting_input<br>tests/flows/test_world_weather.gd::test_hero_storm_loss_returns_game_over_before_expiry_and_later_ships |  |
| ACC-M08-WEATHER-C20 | 非主角沉船：具名船长名册首匹配暂置空→释放→恢复且岗位6；generic永久清名册/港口/在用并释放；全部沉没后强度0清active | 1,3 | covered | tests/flows/test_world_weather.gd::test_nonhero_storm_named_rescue_generic_loss_and_zero_strength_clear_active<br>tests/unit/test_world_fleet_writes.gd::test_generic_ship_loss_clears_first_roster_and_membership_before_release<br>tests/unit/test_world_fleet_writes.gd::test_named_ship_loss_restores_first_roster_slot_before_release<br>tests/unit/test_world_fleet_writes.gd::test_ship_loss_cannot_release_hero_or_invalid_uid |  |
| ACC-M08-WEATHER-C21 | 写入接口先校验后写、无随机；缺舰队服务/船型/强度越界时诊断并跳过，不改舰队 | 1,3 | covered | tests/flows/test_world_weather.gd::test_invalid_strength_writer_diagnoses_without_mutating_fleet<br>tests/flows/test_world_weather.gd::test_missing_weather_service_and_ship_type_warn_and_skip_this_weather<br>tests/unit/test_world_fleet_writes.gd::test_condition_commit_is_validated_before_any_write_and_has_no_random |  |
| ACC-M08-WEATHER-C22 | 鼠害/坏血病生成边界：天数>30且R(floor(等级/5)+2)==0后R105>Luck；>60时R105>Luck；已存在或出港猫缓存短路不抽 | 2,4 | covered | tests/flows/test_world_disease.gd::test_cat_uses_departure_cache_and_old_disease_survives_day_wrap<br>tests/unit/test_weather.gd::test_disease_generation_boundaries_and_short_circuit |  |
| ACC-M08-WEATHER-C23 | 同夜施效顺序：食水→鼠生成→每船食物-=min(食物,10)无随机→坏血病生成→每活动船R2后损员min(船员,trunc((100-知识)/5)+R) | 3,4 | covered | tests/flows/test_world_disease.gd::test_new_rats_and_scurvy_apply_same_night_after_food_water |  |
| ACC-M08-WEATHER-C24 | 海上天数255回绕0只抑制新生成，旧鼠害/坏血病仍逐日损失 | 2 | covered | tests/flows/test_world_disease.gd::test_cat_uses_departure_cache_and_old_disease_survives_day_wrap |  |
| ACC-M08-WEATHER-C25 | 疗法：香油只清暴风但总抽R6设10..15天保护；鼠药清10、柠檬汁清20；未知疗法不抽 | 1,4 | covered | tests/flows/test_world_weather.gd::test_cures_keep_other_flags_and_balm_always_consumes_one_draw |  |
| ACC-M08-WEATHER-C26 | 午夜：清公告80与每日字节，保留40预告与疾病；香油天数日减至0不抽 | 3,5 | covered | tests/flows/test_world_weather.gd::test_midnight_clears_daily_byte_and_announcement_not_pending_or_disease |  |
| ACC-M08-WEATHER-C27 | 入港PortCall：flags&=C0，清异常低F与疾病10/20，保留40/80与香油天数，无随机 | 3 | covered | tests/flows/world/test_weather_acceptance.gd::test_port_call_clears_anomaly_and_both_diseases_but_keeps_announcement_bits |  |
| ACC-M08-WEATHER-C28 | 事件槽匹配首个精确坐标；施效前清坐标；40条读尽后坐标0、类型保留旧值，BYTE游标继续并255→0回绕，0,0可再次触发 | 2,3 | covered | tests/unit/test_sea_events.gd::test_queue_consumes_all_records_keeps_type_after_eof_and_wraps_byte |  |
| ACC-M08-WEATHER-C29 | 十个处理器各自写入集合（塞壬/海怪/幽灵船/蝠鲼/圣艾尔摩/凤凰/龙卷/龙/鲸/幽灵船长）且无业务随机；倒序非主角船长选择 | 1,3,4 | covered | tests/flows/test_sea_events.gd::test_all_ten_handlers_preserve_their_distinct_write_sets_without_rng<br>tests/flows/test_sea_events.gd::test_captainless_ship_is_not_a_nonplayer_captain_target<br>tests/flows/test_sea_events.gd::test_kraken_repeated_roster_entry_applies_each_occurrence<br>tests/unit/test_world_fleet_writes.gd::test_event_casualty_keeps_health_and_inventory_writes_validate_atomically<br>tests/unit/test_world_fleet_writes.gd::test_event_goods_and_person_writers_touch_only_declared_fields_without_random<br>tests/unit/test_world_fleet_writes.gd::test_event_vanish_keeps_ship_and_cargo_but_releases_captain_duty |  |
| ACC-M08-WEATHER-C30 | 船员百分比损失：low16乘积后有符号除100截零（2000×25回绕为-155） | 2 | covered | tests/unit/test_sea_events.gd::test_crew_percentage_truncates_signed_low_word_without_health_side_effect |  |
| ACC-M08-WEATHER-C31 | 施效成功依次两段提示510+2t/511+2t；无合格目标静默但仍补队列消耗；无效类型诊断后仍补队列 | 1,6 | covered | tests/flows/test_sea_events.gd::test_effect_precedes_both_texts_and_queue_refill_follows_them<br>tests/flows/test_sea_events.gd::test_invalid_handler_still_refills_and_consumes_without_rng<br>tests/flows/test_sea_events.gd::test_no_eligible_nonhero_suppresses_presentation_but_refills_and_consumes_event<br>tests/flows/world/test_weather_acceptance.gd::test_applied_event_shows_type_pair_texts_and_quiet_event_shows_none |  |
| ACC-M08-WEATHER-C32 | 事件消费后跳过本tick港口/地点瞭望并刷新瞭望范围缓存 | 1,5 | covered | tests/flows/test_lookout_flow.gd::test_consumed_event_skips_lookout_and_refreshes_cached_range |  |
| ACC-M08-WEATHER-C33 | 天气公告、疾病、事件提示等待中读档：旧状态只保留已提交前缀，不补写后续字段或随机 | 3,7 | covered | tests/flows/test_sea_events.gd::test_load_during_event_keeps_committed_effect_without_refilling_old_queue<br>tests/flows/test_world_disease.gd::test_disease_message_adopting_new_state_stops_old_loss_and_rng<br>tests/flows/world/test_weather_acceptance.gd::test_load_during_weather_announcement_stops_before_old_state_damage |  |
| ACC-M08-WEATHER-C34 | 模拟时间节奏：E31=0时仅t%12==0调用风更新（每日6次），读档恢复非0起点后至午夜每tick调用 | 5 | covered | tests/flows/world/test_weather_acceptance.gd::test_environment_cadence_every_twelve_ticks_or_every_tick_after_restore |  |
| ACC-M08-WEATHER-C35 | 宿主计时 | 5 | not_applicable | — | 风流/天气/疾病/海上事件规则只由MOD04模拟时钟驱动，不读宿主墙钟或帧时间；提示停留与音效播放属MOD13表现层，不改变规则状态或随机。 |
| ACC-M08-WEATHER-C36 | 天气/疾病/事件状态存读档往返后继续下一次检查，与未存档运行逐字段、逐随机一致 | 7 | covered | tests/flows/world/test_weather_acceptance.gd::test_weather_and_event_state_roundtrip_then_next_check_matches_unsaved_run |  |
| ACC-M08-WEATHER-C37 | 天气/疾病/海上事件提示的中文原文外键（352..364、473/474、510..529、1031、358/809）绑定真实简繁文案 | 6 | blocked | — | 340..364、473/474、510..529、358/359、809、336/337 已按中文记录号绑定（ui:world.* variants，test_world_text_content.gd）；英文MESSAGE2 1031在中文版没有对应提示（中文1EEE3直接跳1EFFF结束，见world_weather_flow.gd）；粗鲁(+1)变体依赖未研究的通用发言者8F64（C14），故整体仍为blocked。 |
| ACC-M08-WEATHER-C38 | 暴风逐船提交：失船提示中读档保留已提交的前缀，不处理后续船、不刷新强度 | 1,3,4 | covered | tests/flows/world/test_weather_acceptance.gd::test_storm_commits_per_ship_and_load_at_loss_prompt_skips_later_ships_and_strength |  |
| ACC-M08-WEATHER-C39 | 玩家取消/确认 | 1 | not_applicable | — | 风流、天气、疾病与海上事件均为自动结算，原流程没有玩家确认或取消入口；疗法物品的选择取消属MOD06物品流程。 |

## ACC-M09-BINDING

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M09-BINDING-C01 | 数值写覆盖同槽已捕获引用；引用复制保留实体与视图（DOS 无独立 P bank） | 1,3,6 | covered | tests/unit/story/test_story_vars.gd::test_shared_slot_copy_overwrite_and_save_restore |  |
| ACC-M09-BINDING-C02 | 事件入口只清 V63，其余 WORD 槽与旗标保留 | 1,3 | covered | tests/unit/story/test_story_vars.gd::test_enter_only_clears_63_and_chapter_clears_four_flag_bytes |  |
| ACC-M09-BINDING-C03 | bank 槽边界 v0/v63、WORD 回绕、v64 非原槽；公共与个人 bank 隔离并可存读 | 2,3,7 | covered | tests/unit/story/test_story_binding_refs.gd::test_bank_slot_boundaries_v0_v63_and_named_v64_isolated_by_scope |  |
| ACC-M09-BINDING-C04 | D0 只读一次索引槽低 8 位；绑定后改写索引槽不重选实体 | 2,3 | covered | tests/unit/story/test_story_projection.gd::test_capture_owner_and_read_byte_zero_extend |  |
| ACC-M09-BINDING-C05 | DC 即时实体捕获后经命名视图写文本字段，保存 text_id 不存当前语言字面串 | 1,3,6 | covered | tests/flows/story/test_event_runner.gd::test_formatted_name_keeps_text_identity_and_cash_scaling_width |  |
| ACC-M09-BINDING-C06 | BYTE 字段读入共享槽零扩展；BYTE 写入只改低 8 位并保留其余位 | 2 | covered | tests/unit/story/test_story_projection.gd::test_capture_owner_and_read_byte_zero_extend<br>tests/unit/story/test_story_projection.gd::test_packed_discovery_write_preserves_static_category_but_rejects_category_change |  |
| ACC-M09-BINDING-C07 | 布尔位域按掩码装配，不把 true 当作整数 1 | 2 | covered | tests/unit/story/test_story_projection.gd::test_boolean_mask_is_not_integer_one |  |
| ACC-M09-BINDING-C08 | 视图不匹配或越类写入诊断失败且不改状态 | 1,3 | covered | tests/unit/story/test_story_projection.gd::test_mismatched_reference_fails_without_mutation<br>tests/unit/story/test_story_projection.gd::test_projection_cannot_change_captured_entity_kind |  |
| ACC-M09-BINDING-C09 | 同字节静态类别与动态发现旗标组合写：静态位原样带回，改动静态类别拒绝 | 1,3 | covered | tests/unit/story/test_story_projection.gd::test_packed_discovery_write_preserves_static_category_but_rejects_category_change |  |
| ACC-M09-BINDING-C10 | 命名数组末后游标可比较不可解引用 | 2 | covered | tests/unit/story/test_story_projection.gd::test_named_cursor_end_comparison_and_dereference_boundary |  |
| ACC-M09-BINDING-C11 | type19 名称引用单元必须显式加载后才能作字符串使用 | 1,6 | covered | tests/unit/story/test_story_projection.gd::test_name_cell_requires_load_before_string_use |  |
| ACC-M09-BINDING-C12 | type18 殖民地共享临时文本：重载改变旧引用读到的内容，读档不恢复 scratch | 3,7 | covered | tests/unit/story/test_story_projection.gd::test_colony_reload_updates_old_references_and_load_does_not_restore_scratch |  |
| ACC-M09-BINDING-C13 | persons:2C 舰队字节写入：FF 无、FE 预留、槽号解析 UID、无对应槽为悬空 | 2,3 | covered | tests/unit/story/test_story_projection.gd::test_person_fleet_byte_write_updates_named_link_and_uid |  |
| ACC-M09-BINDING-C14 | 船/舰队等可复用实体从槽捕获后只保存 UID，不追随槽号复用 | 3 | covered | tests/unit/story/test_story_binding_refs.gd::test_reusable_ship_capture_keeps_uid_after_slot_reuse_and_missing_slot_fails |  |
| ACC-M09-BINDING-C15 | 捕获槽无对应实体时诊断失败，不伪造实体 | 1 | covered | tests/unit/story/test_story_binding_refs.gd::test_reusable_ship_capture_keeps_uid_after_slot_reuse_and_missing_slot_fails |  |
| ACC-M09-BINDING-C16 | 引用算术只走离线证明的字段迁移并保留捕获所有者；未证位移诊断失败不改槽 | 1,3 | covered | tests/unit/story/test_story_binding_refs.gd::test_reference_arithmetic_moves_between_named_fields_and_unmatched_fails_without_write |  |
| ACC-M09-BINDING-C17 | 数组下标先捕获后选择：WORD 按 32768、BYTE 按 65536 取模，再查实际长度；缺捕获失败 | 2,3 | covered | tests/unit/story/test_story_binding_refs.gd::test_array_capture_keeps_first_index_and_select_wraps_modulus_then_checks_bounds |  |
| ACC-M09-BINDING-C18 | 引用与 FF/FFFF 哨兵比较恒不等；非哨兵数值或非同数组顺序比较诊断失败 | 1,2 | covered | tests/unit/story/test_story_binding_refs.gd::test_reference_sentinel_comparison_and_unproven_order_fail |  |
| ACC-M09-BINDING-C19 | 引用槽随存档持久；旧档无 runtime_slots 兼容；含地址的伪引用拒绝读入 | 7 | covered | tests/unit/story/test_story_save.gd::test_old_archive_roundtrip_and_reference_overlay_persistence<br>tests/unit/story/test_story_vars.gd::test_old_numeric_state_round_trip_and_bad_reference_rejected |  |
| ACC-M09-BINDING-C20 | 扩展内容命名槽按 bank 隔离并持久，不占原 64 槽 | 3,7 | covered | tests/unit/story/test_story_vars.gd::test_named_extension_slots_are_persistent_and_bank_isolated |  |
| ACC-M09-BINDING-C21 | 真实目录 7 个原版脚本显式登记并按清单 SHA 校验，损坏拒绝加载 | 6 | covered | tests/flows/story/test_story_catalog.gd::test_built_catalog_loads_routes_and_colony_names<br>tests/flows/story/test_story_catalog.gd::test_original_catalog_is_explicit_and_integrity_checked |  |
| ACC-M09-BINDING-C22 | 真实转换内容 878 个 D0/DC 全部为命名字段视图，执行字段无原版偏移/类型码残留 | 6 | covered | tests/flows/story/test_story_real_catalog.gd::test_binding_views_are_named_fields_and_every_text_id_resolves<br>tests/flows/story/test_story_real_catalog.gd::test_catalog_counts_entries_nodes_bindings_and_six_endings |  |
| ACC-M09-BINDING-C23 | 商品 FF 正常取值域：region7 第 6 槽 FF 原样保留，运输起点 0..41 不在 region7 | 2,6 | covered | tests/flows/story/test_story_real_catalog.gd::test_transport_sale_domain_excludes_region_seven_ff_for_original_origin_ports |  |
| ACC-M09-BINDING-C24 | 章切换只清前 4 字节旗标，WORD bank 与后 4 字节旗标保留 | 3 | covered | tests/unit/story/test_story_dispatch.gd::test_exit_requests_section_before_chapter_and_public_reset<br>tests/unit/story/test_story_vars.gd::test_enter_only_clears_63_and_chapter_clears_four_flag_bytes |  |
| ACC-M09-BINDING-C25 | 随机维度：绑定与字段投影不消费任何随机源 | 4 | not_applicable | — | D0/DC 与字段投影没有随机调用；剧情随机 EB/EC/ED 的域、顺序与次数在 ACC-M09-VM-C31/C32 验证。 |
| ACC-M09-BINDING-C26 | 时间维度：绑定与模拟时间、宿主计时无关 | 5 | not_applicable | — | 绑定只读写命名字段，不推进日历也不等待；日期选择器在 ACC-M09-VM-C19，宿主计时见 ACC-M09-VM-C52。 |
| ACC-M09-BINDING-C27 | 全程序别名闭包：3872 候选共享槽写者与 599 间接写是否在绑定与消费之间实际覆盖 | 3 | blocked | — | 研究未闭合：handoff“剩余边界”与 tasks/shared-mechanisms.json SH-PUB-OWNER 明确原版完整传递别名闭包未解；跨入口保留输入的完整历史域亦未证（story-ops.md 事件数据格式）。实现只做保守诊断，不能宣称全局别名正确。 |
| ACC-M09-BINDING-C28 | 引用算术无匹配分支时按已登记原地址表（base+stride×槽+偏移，u16）换成数值继续运算；未登记类别或字段诊断失败不改槽 | 1,3 | covered | tests/unit/story/test_story_reference_address.gd::test_missing_table_still_fails_without_write<br>tests/unit/story/test_story_reference_address.gd::test_unmatched_reference_becomes_original_address_then_plain_number<br>tests/unit/story/test_story_reference_address.gd::test_unregistered_field_or_kind_fails_instead_of_zero |  |

## ACC-M09-ROUTES

- `tests/flows/story/test_real_entries.gd`
- `tools/tests/test_story_reachability.py`

## ACC-M09-TASKS

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M09-TASKS-C01 | 候选查询：公共章须为 0、B16 与 B17 同时置位拦截、行 type 只取原版 0..4 | 1,2 | covered | tests/flows/story/test_story_tasks.gd::test_offers_need_public_chapter_zero_single_invitation_and_original_type_domain |  |
| ACC-M09-TASKS-C02 | 公会入口生成三行候选与 B16 邀请资格：rank≤8、最大名声≥u16((rank+1)²×500)、国籍≠6 | 1,2,4 | covered | tests/flows/story/test_story_task_modes.gd::test_guild_entry_generates_candidates_and_flag16_invitation_gate |  |
| ACC-M09-TASKS-C03 | 公会接受：恢复当时 V3+行到 V8，所选节执行后 V6 低字节为模式；取消不改 | 1,3,7 | covered | tests/flows/story/test_story_tasks.gd::test_guild_row_snapshot_seed_restore_accept_and_cancel_without_rebuilding_candidates |  |
| ACC-M09-TASKS-C04 | 公会拒绝 F8 后再次选择不重新生成本地 type | 1 | covered | tests/flows/story/test_story_tasks.gd::test_guild_rejected_f8_uses_v6_and_does_not_regenerate_local_types |  |
| ACC-M09-TASKS-C05 | 进行中任务时公会只给提示：本港/外港、宝物已持有图；双邀请时本国文案后接 0x3A4 | 1,4,6 | covered | tests/flows/story/test_story_tasks.gd::test_clue_main_one_roll_kept_and_rejected_person_sample_repeats_without_half_redraw<br>tests/flows/story/test_story_tasks.gd::test_guild_with_active_task_or_double_invitation_only_shows_original_notices |  |
| ACC-M09-TASKS-C06 | M01 运输：报价接受/拒绝、起点交付/未交付（放弃/逾期）、目的地全量/部分/零货放弃/逾期 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode01_transport_offer_origin_destination_branches |  |
| ACC-M09-TASKS-C07 | M02 采购：报价（V19 封 250、预付款）、逾期、全量/部分交付、零货放弃退预付 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode02_purchase_offer_expired_delivery_and_refund_branches |  |
| ACC-M09-TASKS-C08 | M03 送信：接受、按期/迟交回报、未送达放弃/逾期、送达首次判期 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode03_letter_accept_report_late_undelivered_and_deliver_branches<br>tests/flows/story/test_story_tasks.gd::test_real_letter_deadline_is_inclusive_and_stepwise_word_wrapped<br>tests/flows/story/test_story_tasks.gd::test_real_letter_report_uses_wrap_before_fame_cap_and_f1_clears_only_flags |  |
| ACC-M09-TASKS-C09 | M04 护航：三档接受、战前 B3、战后消费 B3 与期限 B2、完成全额/半额、未完成放弃/逾期 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode04_escort_accept_battle_flags_complete_and_incomplete_branches |  |
| ACC-M09-TASKS-C10 | M05 讨债：银行报价低/高档与重抽、拒绝、收回按期/迟交/现金不足、未收回继续/放弃/逾期 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode05_debt_bank_offer_collection_and_abandon_branches<br>tests/flows/story/test_story_tasks.gd::test_debt_cash_exceeds_e6_cap_luck_equality_and_repeated_action_is_not_collected_twice<br>tests/flows/story/test_story_tasks.gd::test_debt_escape_same_port_keeps_principal_and_ends_menu |  |
| ACC-M09-TASKS-C11 | M06 王宫货物：首次拒绝三名声/2、交货升爵、零货放弃、本港市场提示 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode06_royal_goods_refuse_consume_giveup_and_market_branches |  |
| ACC-M09-TASKS-C12 | M07/M08 外交访问：首都访问关系 +5/+10 封 100、回本港升爵 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode07_and_mode08_diplomacy_visit_and_report_branches |  |
| ACC-M09-TASKS-C13 | M09 同盟港：目标数=基线本国港+N（V19 不夹紧）、达标升爵 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode09_alliance_target_and_report_branches |  |
| ACC-M09-TASKS-C14 | M10 发现物：首个 flags&B0==20 标记 10 后按难度比较升爵 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode10_discovery_report_marks_first_unreported_and_ranks_up |  |
| ACC-M09-TASKS-C15 | M11 宝物：交付首个匹配宝物、五次 E6(20000)、V40++、BYTE 爵位回绕、发现物标记 | 1,2,3 | covered | tests/flows/story/test_story_tasks.gd::test_clue_main_one_roll_kept_and_rejected_person_sample_repeats_without_half_redraw<br>tests/flows/story/test_story_tasks.gd::test_map_refusal_full_bag_then_first_free_slot_and_discovery_write<br>tests/flows/story/test_story_tasks.gd::test_real_treasure_turnin_removes_first_item_five_payments_and_byte_rank_wrap |  |
| ACC-M09-TASKS-C16 | M12 战略：接受（目标国可为 7）、战前 B3、战后 B2、放弃三名声/2、完成只升爵 | 1,2,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode12_strategy_accept_battle_flags_giveup_and_complete_branches |  |
| ACC-M09-TASKS-C17 | 12 模式 47 分支节点与 6 个真实 F4 节点在转换内容中存在且 F4 终止 | 6 | covered | tests/flows/story/test_story_tasks.gd::test_all_twelve_modes_forty_seven_branch_ids_and_six_real_f4_nodes_exist |  |
| ACC-M09-TASKS-C18 | 王宫：本国且 B17 时 V30 低字节为模式先跑 selector5，再个人 21 后公共 21；个人 F8 阻止公共 | 1,3 | covered | tests/flows/story/test_story_tasks.gd::test_palace_home_country_noncapital_then_personal_veto_blocks_public_report |  |
| ACC-M09-TASKS-C19 | 期限 u16 逐步回绕、含当日按期 | 2,5 | covered | tests/flows/story/test_story_tasks.gd::test_real_letter_deadline_is_inclusive_and_stepwise_word_wrapped |  |
| ACC-M09-TASKS-C20 | 名声奖励 u16 回绕后再封顶 50000 | 2 | covered | tests/flows/story/test_story_tasks.gd::test_real_letter_report_uses_wrap_before_fame_cap_and_f1_clears_only_flags |  |
| ACC-M09-TASKS-C21 | 罚则 80%/90% 嵌套取整，每条 VM 指令截断 | 2 | covered | tests/flows/story/test_story_tasks.gd::test_shared_percent_chains_execute_vm_integer_operations |  |
| ACC-M09-TASKS-C22 | 讨债本金 i16(V19)×50000 不受 E6 封顶；运气相等不逃；收回后不重复收 | 1,2,4 | covered | tests/flows/story/test_story_tasks.gd::test_debt_cash_exceeds_e6_cap_luck_equality_and_repeated_action_is_not_collected_twice |  |
| ACC-M09-TASKS-C23 | 讨债逃跑：R100>运气且 R3==0，同半区 R42/R58 换港，V18 与本金保留 | 1,4 | covered | tests/flows/story/test_story_tasks.gd::test_debt_escape_same_port_keeps_principal_and_ends_menu |  |
| ACC-M09-TASKS-C24 | 宝物线索：港口 R42 一次保留，人物 R41 重抽不重抽半区 | 4 | covered | tests/flows/story/test_story_tasks.gd::test_clue_main_one_roll_kept_and_rejected_person_sample_repeats_without_half_redraw |  |
| ACC-M09-TASKS-C25 | 买地图：拒绝不扣款、满袋只提示、首空位入袋并写发现、成交后扣 1000 | 1,3 | covered | tests/flows/story/test_story_tasks.gd::test_map_refusal_full_bag_then_first_free_slot_and_discovery_write |  |
| ACC-M09-TASKS-C26 | 酒馆任务动作：取消/无目标/门槛不满不消费随机；请酒先付款且不加普通忠诚 | 1,4 | covered | tests/flows/story/test_story_tasks.gd::test_pub_drink_pays_before_task_map_refusal_without_ordinary_loyalty<br>tests/flows/story/test_story_tasks.gd::test_pub_task_cancel_absent_candidate_and_failed_gate_uses_ordinary_gossip |  |
| ACC-M09-TASKS-C27 | 任务文案或 VM 显示中读档替换：在随机与写入之前停止 | 1,7 | covered | tests/flows/story/test_story_tasks.gd::test_task_text_load_rebind_stops_before_random_or_writes<br>tests/flows/story/test_story_tasks.gd::test_vm_ui_load_prevents_pending_exit_and_following_write |  |
| ACC-M09-TASKS-C28 | 任务文案外键与独立读取的 MESSAGE 索引一致 | 6 | covered | tests/flows/story/test_story_tasks.gd::test_text_id_table_matches_independently_read_original_message_index |  |
| ACC-M09-TASKS-C29 | 运输 E2 五货槽已满仍插 0 并推进任务，不回滚 | 1,3 | covered | tests/flows/story/test_story_task_modes.gd::test_mode01_transport_offer_origin_destination_branches |  |
| ACC-M09-TASKS-C30 | 完成清理只清前 4 字节旗标，V 槽（如 V40）保留 | 3 | covered | tests/flows/story/test_story_tasks.gd::test_real_letter_report_uses_wrap_before_fame_cap_and_f1_clears_only_flags |  |
| ACC-M09-TASKS-C31 | 任务进行中存读档后继续回报，读档后推进不回写旧状态 | 7 | covered | tests/flows/story/test_story_task_modes.gd::test_task_progress_survives_save_round_trip_and_reports_after_load |  |
| ACC-M09-TASKS-C32 | 宿主计时：任务期限只按模拟日历判，不存在自治计时器 | 5 | not_applicable | — | 合同明确“deadline checked by event branch, not autonomous timer”；模拟日期判期由 C19 覆盖，规则层无宿主计时。 |
| ACC-M09-TASKS-C33 | M12 目标国 7 时放弃询问本事件无 C8/D4 文案：E9 沿用同一状态内上一事件的格式结果；会话内无前值时问现代兜底句 | 1,6 | covered | tests/flows/story/test_story_task_modes.gd::test_mode12_target7_giveup_confirm_reuses_previous_event_format_buffer<br>tests/flows/story/test_story_task_modes.gd::test_mode12_target7_giveup_without_session_format_result_asks_fallback |  |
| ACC-M09-TASKS-C34 | 任意世界状态下任务目标可完成性与全自然历史可达性 | 1 | blocked | — | 研究明确不穷举全自然历史；“不能保证任何世界状态下都有可完成目标”属研究边界，需 M6 端到端与后续研究，不在规则单测范围。 |
| ACC-M09-TASKS-C35 | 会话内从未格式化（新游戏或读档后首次）即遇 E9 时，问现代兜底句 | 6,7 | covered | tests/flows/story/test_story_task_modes.gd::test_mode12_target7_giveup_without_session_format_result_asks_fallback |  |

## ACC-M09-VM

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M09-VM-C01 | 入口按目录顺序首匹配，精确参数与通配均取第一条 | 1 | covered | tests/unit/story/test_story_dispatch.gd::test_wildcard_domain_and_first_match |  |
| ACC-M09-VM-C02 | 通配阈值：公共 calltype<130、个人 <100 的边界 | 2 | covered | tests/unit/story/test_story_dispatch.gd::test_wildcard_domain_and_first_match |  |
| ACC-M09-VM-C03 | 个人入口拒绝章 FF 与 E28 bit40 关闭；公共不受影响；章节或触发种类不同不匹配 | 1,2 | covered | tests/unit/story/test_story_vm_ops.gd::test_personal_selector_rejects_chapter_ff_and_disabled_option_but_public_does_not |  |
| ACC-M09-VM-C04 | 选中入口正文失败不再尝试下一条 | 1 | covered | tests/flows/story/test_story_service.gd::test_failed_first_body_is_not_retried_and_extension_rng_is_isolated<br>tests/flows/story/test_story_service.gd::test_public_63_blocks_personal_and_failed_body_does_not_retry |  |
| ACC-M09-VM-C05 | 建筑分派公共先个人后；公共 V63 非零跳过个人 | 1,3 | covered | tests/flows/story/test_story_service.gd::test_public_63_blocks_personal_and_failed_body_does_not_retry |  |
| ACC-M09-VM-C06 | 战前个人 A1 再公共 A1；第一个 F8 取消跳过第二个 | 1 | covered | tests/flows/story/test_battle_hooks.gd::test_personal_f8_skips_public_and_returns_local_cancellation<br>tests/flows/story/test_battle_hooks.gd::test_pre_personal_then_public_interception_does_not_block_second_bank |  |
| ACC-M09-VM-C07 | 战后公共 A2 再个人 A2，各 bank 使用当时 V60，不走建筑 V63 拦截 | 1,3 | covered | tests/flows/story/test_battle_hooks.gd::test_post_uses_each_modified_v60_and_never_public_v63_building_gate |  |
| ACC-M09-VM-C08 | 海上日 A0 只走个人 bank，按航海日低字节，每个模拟日至多一次 | 1,5 | covered | tests/flows/story/test_sea_day_hook.gd::test_multiple_actions_do_not_repeat_and_load_reruns_day_hook_once<br>tests/flows/story/test_sea_day_hook.gd::test_new_day_entry_once_after_date_increment_and_before_weather<br>tests/flows/story/test_sea_day_hook.gd::test_noon_departure_skips_but_sea_load_reruns_once |  |
| ACC-M09-VM-C09 | 触发参数按 JSON 数值等值比较，结构不同不匹配 | 1 | covered | tests/unit/story/test_story_dispatch.gd::test_json_entity_id_matches_numeric_leaf_but_rejects_other_structures |  |
| ACC-M09-VM-C10 | 扩展脚本在原版之后分派，独立 bank/阶段与 ext 随机，不抢原版首匹配 | 1,4 | covered | tests/flows/story/test_story_service.gd::test_failed_first_body_is_not_retried_and_extension_rng_is_isolated |  |
| ACC-M09-VM-C11 | F0/F1 延后：退出后先节后章；F1 清前 4 字节旗标；公共章节归零 | 1,3 | covered | tests/flows/story/test_event_runner.gd::test_f2_stops_successor_but_applies_f0_before_f1_and_clears_flags<br>tests/flows/story/test_event_runner.gd::test_native_exit_rng_zero_unknown_continues_and_f8<br>tests/unit/story/test_story_dispatch.gd::test_exit_requests_section_before_chapter_and_public_reset |  |
| ACC-M09-VM-C12 | F2 立即停止当前事件，不执行后继 | 1 | covered | tests/flows/story/test_event_runner.gd::test_f2_stops_successor_but_applies_f0_before_f1_and_clears_flags |  |
| ACC-M09-VM-C13 | F8 清返回控制但继续解释 | 1 | covered | tests/flows/story/test_event_runner.gd::test_native_exit_rng_zero_unknown_continues_and_f8 |  |
| ACC-M09-VM-C14 | F4 参数 0..5：清 CA4 02h/40h，发结局事件，终止解释器，不提交延后 F0/F1 | 1,2,3 | covered | tests/flows/story/test_event_runner.gd::test_say_choose_service_and_ending_do_not_commit_delayed_requests<br>tests/flows/story/test_story_native.gd::test_six_f4_clear_only_two_settings_and_terminate_before_pending_exits<br>tests/flows/story/test_story_tasks.gd::test_all_twelve_modes_forty_seven_branch_ids_and_six_real_f4_nodes_exist |  |
| ACC-M09-VM-C15 | F4 参数 0F：中文 CH38551 生涯保存链，返回 GAME_OVER（生涯结束），只清设置 02h 位、保留 40h；越界参数只诊断 | 2 | covered | tests/flows/story/test_story_native.gd::test_f4_0f_returns_career_terminal_and_preserves_bit40 |  |
| ACC-M09-VM-C16 | 中文版普通 F4：结局前提供一次存档机会，取消仍继续结局演出后回标题 | 1,7 | blocked | — | EndingFlow 已接通保存机会、取消继续与回标题；tests/flows/app/test_ending_flow.gd::test_six_main_routes_save_cancel_still_play_then_return_without_rng_draws 提供六路合成回归。当前仍缺本编号从真实中文 F4 入口到保存、演出、标题的完整联动验收映射；不以已有代码或合成路由测试替代该端到端边界，保留 blocked。 |
| ACC-M09-VM-C17 | UI 等待中读档/服务替换：停止执行，不写答案、不提交延后请求 | 1,7 | covered | tests/flows/story/test_event_runner.gd::test_menu_service_replacement_stops_answer_write_before_runner_exit<br>tests/flows/story/test_story_tasks.gd::test_vm_ui_load_prevents_pending_exit_and_following_write |  |
| ACC-M09-VM-C18 | 赋值 00/04/0C/10/14/1C 写 WORD；05/0D/11/1D 读 BYTE 零扩展 | 2 | covered | tests/unit/story/test_story_vm_ops.gd::test_assign_word_copy_and_byte_read_zero_extends_into_word_slot |  |
| ACC-M09-VM-C19 | 状态选择器：年/月/日/tick/当前港 BYTE，世界格 u16(x/24+90*(y/24))，未知选择器诊断 | 2,5,6 | covered | tests/unit/story/test_story_projection.gd::test_duel_projection_uses_service_query_and_unwired_is_safe<br>tests/unit/story/test_story_vm_ops.gd::test_state_selectors_read_calendar_port_byte_and_world_cell_word |  |
| ACC-M09-VM-C20 | 2C 旗标赋值：非零置位、零清位 | 1 | covered | tests/unit/story/test_story_vm_ops.gd::test_flag_set_and_ac_ad_flag_conditions_use_zero_or_one |  |
| ACC-M09-VM-C21 | 算术 40/41/42/43/4C/4D/4E/4F/6C/6D：每步 u16 回绕，除法无符号截断，立即数与槽操作数同义 | 2 | covered | tests/flows/story/test_event_runner.gd::test_all_numeric_operators_and_unsigned_mixed_comparison<br>tests/flows/story/test_story_tasks.gd::test_shared_percent_chains_execute_vm_integer_operations<br>tests/unit/story/test_story_vm_ops.gd::test_each_arithmetic_operator_truncates_every_step_to_unsigned_word |  |
| ACC-M09-VM-C22 | 除零写 FFFF 并报错误诊断 | 2 | covered | tests/flows/story/test_event_runner.gd::test_all_numeric_operators_and_unsigned_mixed_comparison<br>tests/unit/story/test_story_vm_ops.gd::test_each_arithmetic_operator_truncates_every_step_to_unsigned_word |  |
| ACC-M09-VM-C23 | 条件 80/8C 等于、81/8D 不等、82/8E/92 大于等于、83/8F 小于等于，均无符号；未知比较诊断 | 1,2 | covered | tests/unit/story/test_story_vm_ops.gd::test_each_comparison_operator_is_unsigned_at_word_and_byte_boundaries |  |
| ACC-M09-VM-C24 | 混合宽度比较两侧各按自身宽度读取，不把 WORD 侧截成 BYTE | 2 | covered | tests/flows/story/test_event_runner.gd::test_all_numeric_operators_and_unsigned_mixed_comparison<br>tests/unit/story/test_story_vm_ops.gd::test_each_comparison_operator_is_unsigned_at_word_and_byte_boundaries |  |
| ACC-M09-VM-C25 | AC/AD 旗标等于 0/1 条件 | 1 | covered | tests/unit/story/test_story_vm_ops.gd::test_flag_set_and_ac_ad_flag_conditions_use_zero_or_one |  |
| ACC-M09-VM-C26 | FE 跳转到目标节点；节点缺失或未知操作诊断并取消 | 1 | covered | tests/unit/story/test_story_vm_ops.gd::test_fe_jump_follows_target_and_missing_node_cancels_with_diagnostic |  |
| ACC-M09-VM-C27 | C8 格式化显示 MES；取消结束事件且不提交延后请求 | 1,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_consecutive_c8_join_one_page_and_only_c7_waits_without_random<br>tests/unit/story/test_story_vm_ops.gd::test_c8_appends_without_wait_and_c7_cancel_stops_event_dropping_pending_exits |  |
| ACC-M09-VM-C28 | C9 按换行拆选项写回槽；取消写 255 后继续 | 1,2,6 | covered | tests/flows/story/test_event_runner.gd::test_c9_builds_three_options_and_cancel_writes_255_then_continues |  |
| ACC-M09-VM-C29 | D4 只格式化不显示，命名文本字段写 text_id；带动态参数诊断 | 1,6 | covered | tests/flows/story/test_event_runner.gd::test_formatted_name_keeps_text_identity_and_cash_scaling_width |  |
| ACC-M09-VM-C30 | E9 确认成功置位；拒绝只清本字节最低位到目标位；无格式文本诊断 | 1,2,3 | covered | tests/unit/story/test_story_vm_ops.gd::test_e9_accept_sets_flag_and_refusal_clears_low_bits_through_target_in_same_byte |  |
| ACC-M09-VM-C31 | EB 剧情随机：上界 0 写 0 不推进；非零按 u16 上界调用 story 源一次，不碰 main | 2,4 | covered | tests/flows/story/test_event_runner.gd::test_native_exit_rng_zero_unknown_continues_and_f8<br>tests/unit/story/test_story_vm_ops.gd::test_eb_nonzero_bound_consumes_exactly_one_story_roll_in_unsigned_domain |  |
| ACC-M09-VM-C32 | EC 以 s16 左移 8 写 seed；ED 逻辑右移 8 截 WORD 写槽，均不消费随机 | 2,4 | covered | tests/flows/story/test_event_runner.gd::test_ec_ed_signed_seed_write_and_unsigned_word_read_without_roll |  |
| ACC-M09-VM-C33 | 分派播种：Windows 43F830/43F9F0 公式与 DOS 38680/387D6 等价 | 4 | blocked | — | 研究未证 DOS 等价：story_service._seed 保留 Windows 历史合同并发 story.dispatch_seed_dos_pending 诊断（TODO(needs-research)），hero+26/+24 字段亦缺 DOS 绑定；不能宣称 DOS 已核。 |
| ACC-M09-VM-C34 | EA 现金按 s32 除 10000 向零取整后 u16 写槽 | 2 | covered | tests/flows/story/test_event_runner.gd::test_formatted_name_keeps_text_identity_and_cash_scaling_width |  |
| ACC-M09-VM-C35 | E4 设置/E6 增加/E7 扣除现金：s16 转 u32、600000000 上限、扣除不足归零 | 1,2 | covered | tests/flows/story/test_story_native.gd::test_task_money_signed_word_cap_and_e7_floor<br>tests/unit/story/test_story_vm_ops.gd::test_e4_sets_signed_word_cash_and_e6_negative_wraps_before_cap |  |
| ACC-M09-VM-C36 | E2 装货同货优先且不写数量槽；E3 先捕获两输入、清零后写回剩余库存，零请求为查询 | 1,3 | covered | tests/flows/story/test_story_native.gd::test_load_preserves_request_and_prefers_same_goods_over_empty<br>tests/flows/story/test_story_native.gd::test_same_slot_unload_captures_both_inputs_before_clear<br>tests/flows/story/test_story_native.gd::test_unload_returns_remaining_and_zero_request_queries |  |
| ACC-M09-VM-C37 | EE 活动船可用货舱逐船 u16 累加，只读 | 2 | covered | tests/flows/story/test_story_native.gd::test_ee_is_free_cargo_not_crew |  |
| ACC-M09-VM-C38 | E8 直接调用决斗，不领奖、不清算海战 | 1 | covered | tests/flows/story/test_story_native.gd::test_e8_runs_direct_duel_and_selector_six_keeps_balance |  |
| ACC-M09-VM-C39 | F9 预留赠船（第二操作数不传入），FA 激活失败保留预留 | 1,3 | covered | tests/flows/story/test_story_native.gd::test_gift_reservation_survives_activation_failure_then_uses_automatic_candidate |  |
| ACC-M09-VM-C40 | FB 加入使用即时人物，满名册仍写岗位/港口部分效果 | 1,3 | covered | tests/flows/story/test_story_native.gd::test_join_uses_immediate_person_and_preserves_full_roster_partial_effect |  |
| ACC-M09-VM-C41 | 文本参数 $d 为 u16、$r 必须是字符串引用、$n/$s 取当前主角 | 1,6 | covered | tests/flows/story/test_story_native.gd::test_dollar_bindings_use_runtime_names_unsigned_slot_and_explicit_string |  |
| ACC-M09-VM-C42 | 未接线原生每个命令只诊断一次并继续后继 | 1 | covered | tests/flows/story/test_event_runner.gd::test_native_exit_rng_zero_unknown_continues_and_f8<br>tests/flows/story/test_event_runner.gd::test_unwired_native_diagnostic_once_per_command_across_runs |  |
| ACC-M09-VM-C43 | 原生 C0/C5：窗口 n<4 选择或新开，栈最多 2 层；C5 只切到栈中窗口 | 1,5,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_c0_selects_or_pushes_at_most_two_and_full_stack_still_moves_current<br>tests/unit/story/test_story_presentation_ops.gd::test_c5_switches_only_to_window_already_on_stack<br>tests/unit/story/test_story_presentation_ops.gd::test_window_stack_survives_events_but_resets_when_state_is_replaced |  |
| ACC-M09-VM-C44 | 原生 C3：弹出一层，栈顶非零才恢复底图，零号窗口清文字区；再选下层或置空 | 1,5,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_c3_pops_one_layer_restoring_background_only_for_nonzero_top |  |
| ACC-M09-VM-C45 | 原生 C4：清空窗口栈，当前窗口为空 | 1,5,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_c4_closes_all_windows_and_later_portrait_has_no_window<br>tests/unit/story/test_story_presentation_ops.gd::test_window_stack_survives_events_but_resets_when_state_is_replaced |  |
| ACC-M09-VM-C46 | 原生 C7：显示继续标记并等待输入；C8 只追加不等待 | 1,5,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_consecutive_c8_join_one_page_and_only_c7_waits_without_random<br>tests/unit/story/test_story_presentation_ops.gd::test_other_prompt_ends_unwaited_page<br>tests/unit/story/test_story_vm_ops.gd::test_c8_appends_without_wait_and_c7_cancel_stops_event_dropping_pending_exits |  |
| ACC-M09-VM-C47 | 原生 CA：音乐请求（0x15 带关闭后重启标记；驱动等待不建模） | 1,5,6 | covered | tests/flows/story/test_story_native.gd::test_ca_uses_request_and_preserves_all_random_sources |  |
| ACC-M09-VM-C48 | 原生 CB：插图取 EVENT(主角+1) 成员，基数表累加，文件号非法时基数退 0 | 1,5,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_cb_reads_event_file_of_current_hero_with_cumulative_base<br>tests/unit/story/test_story_presentation_ops.gd::test_cb_with_out_of_range_file_digit_falls_back_to_base_zero_only<br>tools/tests/test_story_presentation_counts.py::test_cb_uses_25_event_member_pairs_at_fixed_origin |  |
| ACC-M09-VM-C49 | 原生 CC：立即 WORD 头像成员画入当前窗口（不是人物 ID） | 1,5,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_cc_draws_immediate_word_member_into_current_window |  |
| ACC-M09-VM-C50 | 原生 CD：槽值低 16 位作头像成员画入当前窗口 | 1,5,6 | covered | tests/unit/story/test_story_presentation_ops.gd::test_cd_draws_low_word_of_slot_value_at_draw_time |  |
| ACC-M09-VM-C51 | 原生 D1：由变量槽选择实体的业务调用 | 1,5,6 | blocked | — | #322已核：敌方在移动扫描/日调度中主动开战时，C2EA为发起舰队槽，海战前剧情期间不被改写（c2ea-dispatch-context.md），现代经WorldService.dispatch_slot传入D1，38A4E已实现；Al的142E据此通过。玩家主动开战、港口事件、读档后等其他D1入口的C2EA仍未核，按未知诊断取消，整项保持blocked。 |
| ACC-M09-VM-C52 | 宿主计时：解释器核心不读宿主时钟、不按真实时间等待 | 5 | not_applicable | — | 核心解释器只按节点推进，不读宿主时钟；模拟日期由 MOD04 维护（C08/C19）。C7/CA 等宿主等待属于表现层，已有 C46/C47 的 covered 测试映射；本项仅声明解释器核心的计时维度不适用，不再引用历史表现指令阻塞。 |
| ACC-M09-VM-C53 | 剧情状态存读档往返与海上日标记续行；海上读档后补做一次当日 A0（中文1B445→204C0，TIME-3），同日其余行动不重复 | 5,7 | covered | tests/flows/story/test_sea_day_hook.gd::test_multiple_actions_do_not_repeat_and_load_reruns_day_hook_once<br>tests/flows/story/test_sea_day_hook.gd::test_noon_departure_skips_but_sea_load_reruns_once<br>tests/unit/story/test_story_save.gd::test_old_archive_roundtrip_and_reference_overlay_persistence |  |
| ACC-M09-VM-C54 | 海上日钩子导致结束或替换状态时不触碰新状态、不重复标记 | 1,5,7 | covered | tests/flows/story/test_sea_day_hook.gd::test_date_event_replacement_never_marks_or_runs_new_day_hook<br>tests/flows/story/test_sea_day_hook.gd::test_hook_gameover_closes_calendar_and_replacement_does_not_touch_new_state |  |
| ACC-M09-VM-C55 | DOS 版差：阿兰赠物扫描全部 20 槽，先记首空位仍检查后续是否已持有 0x25 | 1,3,6 | covered | tests/flows/story/test_story_real_catalog.gd::test_dos_ali_gift_scans_all_twenty_slots_before_granting_first_free |  |
| ACC-M09-VM-C56 | 真实目录 745 入口、24731 节点、6 个 F4（0..5）；全部 C8/C9/D4/FA text_id 可解析 | 6 | covered | tests/flows/story/test_story_real_catalog.gd::test_binding_views_are_named_fields_and_every_text_id_resolves<br>tests/flows/story/test_story_real_catalog.gd::test_catalog_counts_entries_nodes_bindings_and_six_endings |  |
| ACC-M09-VM-C57 | 除零写 FFFF 后是否终止本事件（43CF60 错误调用的续行语义） | 1 | blocked | — | DOS 除零后的续行证据缺失：event_runner._arithmetic 标 TODO(needs-research)，当前写 FFFF+诊断后按原图继续；属 #152“坏档、越界、除零保守策略”条目，留研究批。 |
| ACC-M09-VM-C58 | 到港入口钩子 port_entry 的原版 context | 1,6 | blocked | — | 研究只核建筑实际 context，原版目录无 port_entry 入口；story_service.run_port_entry_hooks 标 TODO(needs-research) 只服务扩展事件，K13 联接留后续。 |
| ACC-M09-VM-C59 | 公共外交取消：重置公共章节，AND F8 只清 B16..B18，个人与数值槽保留 | 1,3 | covered | tests/unit/story/test_story_vm_ops.gd::test_public_diplomacy_cancel_resets_public_phase_and_only_low_three_flag_bits |  |

## ACC-M10-COMMAND

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M10-COMMAND-C01 | 情报MENU51七项全量分派与取消回命令，不结束行动 | 1,3,5,6 | covered | tests/flows/combat/test_information_flow.gd::test_seven_information_branches_return_without_committing_turn<br>tests/unit/combat/test_player_commands.gd::test_information_and_cancelled_item_return_without_random_or_action |  |
| ACC-M10-COMMAND-C02 | MENU51第5/6项bit20/40可用位、拒绝及输入边界 | 1,2,3 | covered | tests/unit/combat/test_command_matrix.gd::test_information_items_five_and_six_cover_every_enable_branch |  |
| ACC-M10-COMMAND-C03 | 作戰一覽完整文字00046026..00046081及嵌套参数 | 6 | covered | tests/unit/combat/test_command_matrix.gd::test_operation_rows_follow_player_chain_and_serial_is_ordinal_plus_one<br>tests/unit/combat/test_command_matrix.gd::test_operation_status_column_for_every_order_byte_and_target_shape |  |
| ACC-M10-COMMAND-C04 | 四类信息面板、作战标记与未研究诊断只读 | 1,3,6 | covered | tests/unit/combat/test_command_matrix.gd::test_information_without_services_reports_once_and_opens_nothing<br>tests/unit/combat/test_command_matrix.gd::test_unresearched_panel_reports_once_per_kind_and_stays_read_only |  |
| ACC-M10-COMMAND-C05 | 海战道具完整共用父流程，完成或取消均不结束行动 | 1,3,5 | covered | tests/unit/combat/test_command_matrix.gd::test_successful_battle_item_use_returns_to_same_ship_command |  |
| ACC-M10-COMMAND-C06 | 菜单/选择器choose等待、panel不耗随机并诊断 | 4,5 | blocked | — | 原版情报面板/选择器等待的完整随机关系仍待研究（docs/architecture/modules/combat.md M5-A“仍未知”）；现行批准的计数策略由ACC-X-RNG-BOUND与ACC-M13-INPUT覆盖，不能据此宣称原版等价。见 #152。 |
| ACC-M10-COMMAND-C07 | 战斗临时窗口无新增合法存档入口 | 7 | not_applicable | — | 本批海战情报/物品临时窗口不是合法存档入口；合法边界恢复由海上和持久化用例另核。 |
| ACC-M10-COMMAND-C08 | 移动/攻击/AI/伤害等其他命令待后续完整展开 | 1,2,3,4,5,6,7 | not_applicable | — | 原综合占位已拆分为C30..C45逐项展开（移动、几何、命令根、回合、信号、撤退、炮击、接舷、AI、重放、替换、引用、输入绑定），本编号不再承载语义。 |
| ACC-M10-COMMAND-C09 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C10 | 海战选道具并取消后再次出现同船命令；最终等待不改变船命令/船员/耐久/弹药 | 1,3 | covered | tests/flows/world/test_item_use_flow.gd::test_battle_items_return_to_same_unit_command |  |
| ACC-M10-COMMAND-C11 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C12 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C13 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C14 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C15 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C16 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C17 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C18 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C19 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-M10-COMMAND-C20 | 情报第6项依赖后继船，第5项零船员禁用但选格目标仍包含该敌船 | 1,2 | covered | tests/unit/combat/test_information_queries.gd::test_information_enablement_uses_actor_successor_and_visible_qualified_enemy |  |
| ACC-M10-COMMAND-C21 | 视窗外敌船所在舰队仍包含在信息舰队列表 | 1,2 | covered | tests/unit/combat/test_information_queries.gd::test_information_fleet_list_does_not_filter_viewport |  |
| ACC-M10-COMMAND-C22 | 七项脚本分派和子列表/选格取消耗尽；完整游戏状态、actor.orders、round_seq不变 | 1,3,4,5 | covered | tests/flows/combat/test_information_flow.gd::test_seven_information_branches_return_without_committing_turn |  |
| ACC-M10-COMMAND-C23 | orders0x9f与敌role0x80混合向量：六状态文案顺序及目标侧序号文本 | 2,6 | covered | tests/unit/combat/test_information_queries.gd::test_operation_status_uses_order_priority_and_target_identity |  |
| ACC-M10-COMMAND-C24 | 作战一览生产TableMenuSpec的cells非空且options行数与cells一致 | 1,2 | covered | tests/flows/combat/test_information_flow.gd::test_seven_information_branches_return_without_committing_turn |  |
| ACC-M10-COMMAND-C25 | 他船情报视窗外三边界禁用，原点内可选且过滤己船/离脱/零耐久 | 1,2,3 | covered | tests/unit/combat/test_information_queries.gd::test_enemy_information_requires_viewport_and_filters_each_map_boundary |  |
| ACC-M10-COMMAND-C26 | 多敌舰队分支3/4先列舰队、取消回根菜单并绑定选中提督面板 | 1,3 | covered | tests/flows/combat/test_information_flow.gd::test_multiple_enemy_fleets_select_before_panel_and_cancel_to_root |  |
| ACC-M10-COMMAND-C27 | 他船地图选择只保留合格敌船并打开五字段enemy_ship_panel | 1,3,6 | covered | tests/flows/combat/test_information_flow.gd::test_enemy_ship_picker_filters_candidates_and_opens_selected_panel |  |
| ACC-M10-COMMAND-C28 | world缺失连续两次道具输入只报一次诊断，不改船命令或完整状态 | 1,3 | covered | tests/flows/combat/test_information_flow.gd::test_missing_world_reports_once_and_keeps_item_command_in_same_turn |  |
| ACC-M10-COMMAND-C29 | 情报地图取消后的标记残留与分页截断 | 1,6 | blocked | — | 研究未发布原面板分页截断与地图取消标记残留；实现不扩大结论。见 #152。 |
| ACC-M10-COMMAND-C30 | 路径：预算/风/转向费用、障碍与蓄力、撤销保留旧尾、执行以哨兵终止 | 1,2 | covered | tests/unit/combat/test_geometry.gd::test_budget_costs_wind_and_turn_charge<br>tests/unit/combat/test_paths.gd::test_path_respects_obstacle_and_charge_and_fixed_turn_in_place<br>tests/unit/combat/test_paths.gd::test_plan_turn_gate_budget_and_full_undo_restore<br>tests/unit/combat/test_paths.gd::test_undo_preserves_old_tail_and_executor_uses_sentinel_not_count |  |
| ACC-M10-COMMAND-C31 | 几何：六向邻格对称与立方距离；炮击舷侧射程且无视线 | 2 | covered | tests/unit/combat/test_geometry.gd::test_cannon_broadside_range_and_no_line_of_sight<br>tests/unit/combat/test_geometry.gd::test_neighbors_are_symmetric_and_match_cube_distance |  |
| ACC-M10-COMMAND-C32 | 玩家移动：移动/转向取消不结束本船；提交移动后攻击取消仍结束并更新逻辑视窗 | 1,3 | covered | tests/unit/combat/test_player_commands.gd::test_move_and_rotation_cancel_do_not_end_turn<br>tests/unit/combat/test_player_commands.gd::test_move_commit_then_attack_cancel_still_ends_turn |  |
| ACC-M10-COMMAND-C33 | 命令根八项：取消、禁用撤退、拒绝等待回菜单；等待确认结束本船 | 1,6 | covered | tests/unit/combat/test_player_commands.gd::test_root_cancel_disabled_retreat_and_rejected_wait_return_to_menu |  |
| ACC-M10-COMMAND-C34 | 回合：40序位（船序外层四方内层）全交TM4后才加tick；缺日历服务取消且不推进 | 1,5 | covered | tests/unit/combat/test_battle_rounds.gd::test_complete_round_visits_40_positions_and_only_then_increments_tick<br>tests/unit/combat/test_combat_service.gd::test_full_service_runs_one_round_then_night_and_clears_transient_state<br>tests/unit/combat/test_command_matrix.gd::test_round_without_calendar_cancels_after_first_slot_without_ticking |  |
| ACC-M10-COMMAND-C35 | 信号/个别指令：旗舰信号在退出时传播；目标选择取消清锁 | 1,3 | covered | tests/unit/combat/test_player_commands.gd::test_signal_propagates_on_exit_and_order_target_cancel_clears_lock |  |
| ACC-M10-COMMAND-C36 | 撤退：只置离脱位与清对侧已启用锁、地图去占位；结果码随后为3 | 1,3 | covered | tests/unit/combat/test_player_commands.gd::test_retreat_only_sets_exit_and_clears_opposing_enabled_locks |  |
| ACC-M10-COMMAND-C37 | 攻击候选不按视窗过滤 | 1 | covered | tests/unit/combat/test_player_commands.gd::test_attack_candidates_include_attackable_enemy_outside_viewport |  |
| ACC-M10-COMMAND-C38 | 炮击：舍入与低字、R19全表、先钳当前再钳最大，视窗内命中动画随机也属原消费 | 2,4 | covered | tests/unit/combat/test_damage.gd::test_cannon_rounding_and_low_word_then_bound_draws<br>tests/unit/combat/test_damage.gd::test_damage_order_clamps_current_before_maximum_and_animation_draws<br>tests/unit/combat/test_damage.gd::test_original_two_seed_cannon_segments_run_actual_damage_rules<br>tests/unit/combat/test_damage.gd::test_r19_every_value_matches_actual_chinese_table |  |
| ACC-M10-COMMAND-C39 | 接舷：目标归零仍反击、无弹药消耗；乘积先回绕再除 | 2,4 | covered | tests/unit/combat/test_damage.gd::test_boarding_product_wraps_before_division<br>tests/unit/combat/test_damage.gd::test_boarding_reduced_zero_target_still_counterattacks_and_no_ammunition |  |
| ACC-M10-COMMAND-C40 | 击沉/无船员：无船员仍为障碍、经验max×10；击沉清活动与已启用敌锁 | 1,3 | covered | tests/unit/combat/test_battle_rounds.gd::test_crewless_target_stays_obstacle_and_experience_is_max_hull_times_ten<br>tests/unit/combat/test_battle_rounds.gd::test_sink_clears_activity_and_only_enabled_enemy_locks<br>tests/unit/combat/test_result_seams.gd::test_offscreen_boarding_disables_escort_and_reports_name_without_dialogue |  |
| ACC-M10-COMMAND-C41 | AI：目的地评分并列规则、撤退转置与越界候选、可达叶、离脱仍原地转向、锁定目标优先、AI16分派 | 1,2 | covered | tests/unit/combat/test_ai.gd::test_destination_ties_keep_first_y_then_x_and_empty_is_zero<br>tests/unit/combat/test_ai.gd::test_inactive_enemy_contributes_threat_and_later_equal_direction_overwrites<br>tests/unit/combat/test_ai.gd::test_reachable_child_scores_only_arrival_heading<br>tests/unit/combat/test_ai.gd::test_reachable_leaf_lacks_bit10_and_actor_front_is_filtered<br>tests/unit/combat/test_ai.gd::test_retreat_fallback_keeps_equal_and_all_blocked_outputs<br>tests/unit/combat/test_ai.gd::test_retreat_preserves_in_bounds_transposition_and_skips_invalid_four<br>tests/unit/combat/test_ai.gd::test_retreat_scans_reachable_candidates_and_prefers_reachable_exit<br>tests/unit/combat/test_ai_review.gd::test_fire_keeps_locked_boarding_target_ahead_of_cannon_target<br>tests/unit/combat/test_ai_review.gd::test_leaving_ai_still_turns_in_place_and_accumulates_charge<br>tests/unit/combat/test_ai_review.gd::test_rush_keeps_locked_cannon_target_ahead_of_boarding_target<br>tests/unit/combat/test_m3e_boundaries.gd::test_retreat_warning_repeats_for_new_battle_only<br>tests/unit/combat/test_source_oracles.gd::test_ai16_source_dispatch_groups_share_actual_destination_behavior |  |
| ACC-M10-COMMAND-C42 | 原版观察到的8条随机链与固定种子整回合确定性重放（不冒称DOS完整回放） | 4 | covered | tests/unit/combat/test_battle_rounds.gd::test_fixed_seed_full_round_replay_is_deterministic_without_claiming_dos_oracle<br>tests/unit/combat/test_source_oracles.gd::test_all_eight_original_observed_random_chains |  |
| ACC-M10-COMMAND-C43 | 夜间退出先于输入，主队0先于主队1判定 | 1,5 | covered | tests/unit/combat/test_battle_rounds.gd::test_night_exit_precedes_input_and_primary_zero_precedes_primary_one |  |
| ACC-M10-COMMAND-C44 | 读档/上下文替换：事件中替换停止经验与剩弹；开战监听替换不触新状态与UI | 3,7 | covered | tests/unit/combat/test_battle_rounds.gd::test_context_replacement_from_event_stops_before_experience_and_ammo<br>tests/unit/combat/test_combat_service.gd::test_started_listener_replacement_does_not_touch_new_state_or_call_ui |  |
| ACC-M10-COMMAND-C45 | 引用缺失与输入绑定：攻击船长缺失在随机前拒绝；输入spec绑定当前船uid且不耗随机 | 1,3 | covered | tests/flows/combat/test_unit_input_binding.gd::test_move_and_turn_specs_keep_unit_binding_without_rng_changes<br>tests/flows/combat/test_unit_input_binding.gd::test_player_turn_binds_each_command_to_its_unit_without_rng_changes<br>tests/flows/combat/test_unit_input_binding.gd::test_spec_default_is_unbound<br>tests/unit/combat/test_combat_service.gd::test_missing_attack_captain_rejects_before_random_and_damage |  |

## ACC-M10-DUEL

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M10-DUEL-C01 | 玩家门：仅玩家旗舰对敌旗舰，770确认后才R(Luck)；u16(船员+roll)无符号≥目标船员；失败771并走普通接舷；拒绝无随机 | 1,2,4 | covered | tests/unit/combat/test_duel_bridges.gd::test_player_gate_draws_luck_only_after_yes_and_accepted_timeout_returns_true<br>tests/unit/combat/test_duel_bridges.gd::test_player_gate_unsigned_word_wrap_fails_with_771_and_falls_back_to_boarding<br>tests/unit/combat/test_duel_flow.gd::test_player_decline_uses_no_duel_gate_random |  |
| ACC-M10-DUEL-C02 | 玩家方AI与僚舰（即使显式玩家命令）不进玩家门，走普通接舷 | 1,4 | covered | tests/unit/combat/test_duel_flow.gd::test_player_companion_explicit_command_boards_without_confirmation<br>tests/unit/combat/test_duel_flow.gd::test_player_side_ai_boards_without_player_duel_gate |  |
| ACC-M10-DUEL-C03 | 敌方门：R15+敌剑≥玩家剑后才抽R(玩家船员)且Luck≥roll；首门失败不预取第二随机 | 1,4 | covered | tests/unit/combat/test_duel_flow.gd::test_enemy_flagship_gate_and_timeout_skip_boarding<br>tests/unit/combat/test_duel_rules.gd::test_enemy_gate_failed_first_roll_does_not_consume_crew_roll |  |
| ACC-M10-DUEL-C04 | 敌方挑战成功跳过普通接舷路径（含超时） | 1 | covered | tests/unit/combat/test_duel_flow.gd::test_enemy_flagship_gate_and_timeout_skip_boarding |  |
| ACC-M10-DUEL-C05 | 敌方挑战余额两次u8(200-当前值)翻转，返回后取单挑结束时的值而非恢复旧值 | 2,3 | covered | tests/unit/combat/test_duel_bridges.gd::test_enemy_challenge_flips_balance_with_current_values_as_unsigned_byte |  |
| ACC-M10-DUEL-C06 | 对手缓存：同一海战同对手沿用余额、换对手重置100 | 3 | covered | tests/unit/combat/test_duel_flow.gd::test_same_opponent_retains_balance_other_opponent_resets |  |
| ACC-M10-DUEL-C07 | 海战结果：mode0 0→6/200→7，mode1 200→6/0→7；非端点不写结果 | 1,2 | covered | tests/unit/combat/test_duel_flow.gd::test_naval_endpoints_reward_and_support_clear_are_separate<br>tests/unit/combat/test_duel_rules.gd::test_midpoint_timeout_is_not_naval_victory |  |
| ACC-M10-DUEL-C08 | mode1目标role&C0（援军）端点清目标船员、不写结果 | 1,3 | covered | tests/unit/combat/test_duel_flow.gd::test_naval_endpoints_reward_and_support_clear_are_separate |  |
| ACC-M10-DUEL-C09 | 接受挑战返回1不等于胜利：20交换超时也返回接受、结果码不变 | 1 | covered | tests/unit/combat/test_duel_bridges.gd::test_player_gate_draws_luck_only_after_yes_and_accepted_timeout_returns_true<br>tests/unit/combat/test_duel_flow.gd::test_enemy_flagship_gate_and_timeout_skip_boarding |  |
| ACC-M10-DUEL-C10 | 最多20次交替交换；输入取消重试同一AI选择、不撤回已交换余额 | 1,2,4 | covered | tests/unit/combat/test_duel_flow.gd::test_script_timeout_and_cancel_retry_preserve_history_and_rng |  |
| ACC-M10-DUEL-C11 | 伤害公式DOS低字宽度与bonus→negation随机顺序 | 2,4 | covered | tests/unit/combat/test_duel_rules.gd::test_dos_low_word_damage_and_random_order |  |
| ACC-M10-DUEL-C12 | AI选择：单次R10，进攻按武器族、防守按护具≥60/≥20/其余的两门 | 2,4 | covered | tests/unit/combat/test_duel_bridges.gd::test_ai_single_r10_uses_family_and_armor_gates |  |
| ACC-M10-DUEL-C13 | 装备：NPC武器下标min(等级,24)>>3（3改航海%3+3）、护具下标min(航海,24)>>3；玩家只扫已装备 | 2,6 | covered | tests/unit/combat/test_duel_bridges.gd::test_npc_equipment_level_selector_and_player_equipped_scan<br>tests/unit/combat/test_duel_rules.gd::test_equipment_and_menu_tables_match_chinese_source |  |
| ACC-M10-DUEL-C14 | 海战单挑成长：胜10×对手等级否则3×；共享升级或对手剑≥主角才两次R3，剑/勇封顶100 | 1,2,4 | covered | tests/unit/combat/test_duel_bridges.gd::test_reward_ten_or_three_times_level_and_conditional_r3_growth_capped<br>tests/unit/combat/test_duel_flow.gd::test_naval_endpoints_reward_and_support_clear_are_separate |  |
| ACC-M10-DUEL-C15 | 剧情E8直接单挑：mode1余额100起，不领海战经验、不写6/7，余额留给selector6；不推进模拟时间 | 1,3,5 | covered | tests/flows/combat/test_duel_script_bridge.gd::test_e8_starts_at_hundred_reports_midpoint_and_skips_naval_settlement |  |
| ACC-M10-DUEL-C16 | selector6余额生命周期：运行中实时值、结束保留；状态/服务替换后为0 | 3,5 | covered | tests/unit/combat/test_duel_flow.gd::test_live_balance_is_visible_during_round_events<br>tests/unit/combat/test_duel_flow.gd::test_script_timeout_and_cancel_retry_preserve_history_and_rng |  |
| ACC-M10-DUEL-C17 | DOS随机界限0不推进、界限1仍推进（不套Windows n≤1规则） | 2,4 | covered | tests/unit/combat/test_duel_bridges.gd::test_dos_bound_zero_keeps_state_and_bound_one_still_advances |  |
| ACC-M10-DUEL-C18 | 入口拒绝：重入、无效mode、海战缺battle/target、缺人物、海战缺fleet服务，均在随机与写入前 | 1 | covered | tests/unit/combat/test_duel_bridges.gd::test_invalid_entries_reject_before_random_and_state_writes<br>tests/unit/combat/test_duel_flow.gd::test_missing_opponent_rejects_before_rng_or_input |  |
| ACC-M10-DUEL-C19 | 读档替换：首次交换后替换立即退出，不写旧/新状态 | 3,7 | covered | tests/unit/combat/test_duel_flow.gd::test_state_replacement_after_first_exchange_stops_old_duel |  |
| ACC-M10-DUEL-C20 | 余额与对手缓存不入存档，读档后新状态查询为0 | 7 | covered | tests/unit/combat/test_duel_flow.gd::test_script_timeout_and_cancel_retry_preserve_history_and_rng |  |
| ACC-M10-DUEL-C21 | 攻防菜单文案偏移与敌方挑战提示0x4747E | 6 | covered | tests/unit/combat/test_duel_flow.gd::test_enemy_flagship_gate_and_timeout_skip_boarding<br>tests/unit/combat/test_duel_rules.gd::test_equipment_and_menu_tables_match_chinese_source |  |
| ACC-M10-DUEL-C22 | 接缝：缺CombatService时接舷门诊断一次combat.duel_unwired并走普通接舷 | 1,4 | covered | tests/unit/combat/test_duel_bridges.gd::test_missing_combat_service_reports_and_uses_ordinary_boarding |  |
| ACC-M10-DUEL-C23 | 接缝：E8缺CombatService不抽随机不写状态 | 1,4 | covered | tests/flows/combat/test_duel_script_bridge.gd::test_e8_without_combat_service_consumes_no_random |  |
| ACC-M10-DUEL-C24 | E8后继剧情分支（selector6消费与逐剧情后继条件） | 1 | not_applicable | — | 研究明确剧情后继业务归MOD09（ACC-M09族），本族只验证E8入口与余额接口。 |
| ACC-M10-DUEL-C25 | Windows自然样本（BTL-17/19 自然胜、超时延续、剧情救援） | 4 | not_applicable | — | 该证据为Windows原版自然轨迹，DOS中文主基准不重跑；随机与宽度差异按version_boundary不得互换，已由C11 DOS向量覆盖公式。 |

## ACC-M10-INIT

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M10-INIT-C01 | 四侧各10潜在槽：只投影活动描述符、按原槽升序；第11个活动描述符拒绝且不抽随机 | 1,2,4 | covered | tests/unit/combat/test_init_boundaries.gd::test_eleventh_active_descriptor_rejects_before_any_random<br>tests/unit/combat/test_init_boundaries.gd::test_only_active_descriptors_project_in_original_slot_order |  |
| ACC-M10-INIT-C02 | 单位初值：玩家战斗份额u8(100-副-帆)、电脑帆25/桨50；状态取uid副本不改世界 | 2,3 | covered | tests/unit/combat/test_init_boundaries.gd::test_computer_combat_share_follows_sail_or_oar_and_player_wraps_byte<br>tests/unit/combat/test_projection.gd::test_initialization_uses_uid_copies_and_units_before_wind_and_deployment |  |
| ACC-M10-INIT-C03 | 炮型0..7射程与五个火力BYTE（d1恒0、d2..5倍数10/9/8/7）及中文静态炮表 | 2,6 | covered | tests/unit/combat/test_initialization.gd::test_coefficients_cover_every_gun_and_original_first_boat<br>tests/unit/combat/test_source_oracles.gd::test_chinese_static_gun_and_extracted_numeric_tables |  |
| ACC-M10-INIT-C04 | 接舷系数逐步无符号除法后BYTE截断，旗舰或玩家k3、其余k2 | 2 | covered | tests/unit/combat/test_initialization.gd::test_coefficients_cover_every_gun_and_original_first_boat |  |
| ACC-M10-INIT-C05 | 电脑弹药：R(max/5)无条件调用，帆船非商人加基数；界限0不推进 | 2,4 | covered | tests/unit/combat/test_initialization.gd::test_coefficients_cover_every_gun_and_original_first_boat |  |
| ACC-M10-INIT-C06 | 初始命令：R50且勇气≥roll为3否则2；弹药非零且帆船OR10；非海盗商船OR8 | 1,2,4 | covered | tests/unit/combat/test_initialization.gd::test_orders_equality_and_merchant_gun_bits |  |
| ACC-M10-INIT-C07 | 旗舰选择：电脑按最大耐久严格>、平手先者；玩家按主角船长；不读船员与当前耐久 | 1,2 | covered | tests/unit/combat/test_initialization.gd::test_flagship_uses_strict_maximum_then_preserves_physical_slot<br>tests/unit/combat/test_initialization.gd::test_player_flagship_follows_captain_and_not_durability |  |
| ACC-M10-INIT-C08 | 旗舰重排：链头为选中船、其余保持原槽序、序号改写为战斗序号，旗舰命令0x22覆盖 | 3 | covered | tests/unit/combat/test_init_boundaries.gd::test_only_active_descriptors_project_in_original_slot_order<br>tests/unit/combat/test_initialization.gd::test_flagship_uses_strict_maximum_then_preserves_physical_slot |  |
| ACC-M10-INIT-C09 | 无可选旗舰（原槽0不活动、无严格最大或主角缺席）不伪选活动首船并诊断；原槽0为缺省链头 | 1,2 | covered | tests/unit/combat/test_init_boundaries.gd::test_unselectable_flagship_rejects_without_fake_head |  |
| ACC-M10-INIT-C10 | 地形：6×6样本≥0x34为陆84否则1；全海/全陆展开不抽随机 | 2,4 | covered | tests/unit/combat/test_initialization.gd::test_all_sea_and_all_land_expansion_have_no_random |  |
| ACC-M10-INIT-C11 | 混合地形：海块4格边距覆写、移位列怪癖与陆格R2逐次重抽的完整随机链 | 2,4 | covered | tests/unit/combat/test_mixed_initial_trace.gd::test_mixed_terrain_and_occupied_target_preserve_entire_initial_trace<br>tests/unit/combat/test_source_oracles.gd::test_mixed_land_sea_full_map_and_repeated_random_overwrites |  |
| ACC-M10-INIT-C12 | 海岸256掩码全量映射到85..8C或保持84（中文与英文1/4/32/128差异） | 2,6 | covered | tests/unit/combat/test_initialization.gd::test_coast_all_256_masks_match_chinese_static_oracle |  |
| ACC-M10-INIT-C13 | 初始化随机顺序：各侧单位（命令/弹药）→地图→风强R8+1→风向R8×5÷7→部署 | 4 | covered | tests/unit/combat/test_projection.gd::test_initialization_uses_uid_copies_and_units_before_wind_and_deployment |  |
| ACC-M10-INIT-C14 | 部署锚点：x=8*clamp(dx+2,0,4)+10、y=8*(clamp(dy+2,0,4)+1)；朝向(heading*5//7)%6全8值 | 2 | covered | tests/unit/combat/test_init_boundaries.gd::test_heading_table_and_clamped_side_anchor<br>tests/unit/combat/test_projection.gd::test_initialization_uses_uid_copies_and_units_before_wind_and_deployment |  |
| ACC-M10-INIT-C15 | 部署失败无重试上限：旗舰R16-8先x后y成对重抽，护卫围绕旗舰R8-4；数百次失败仍继续 | 1,2,4 | covered | tests/unit/combat/test_init_boundaries.gd::test_deployment_retries_far_beyond_any_cap_in_pair_order<br>tests/unit/combat/test_initialization.gd::test_deployment_draws_pairs_even_when_first_coordinate_is_invalid |  |
| ACC-M10-INIT-C16 | 海岸转换先于部署；占位OR20/40，陆与海岸格不可占 | 1,3 | covered | tests/unit/combat/test_init_boundaries.gd::test_coast_conversion_precedes_placement_and_coast_is_never_occupied<br>tests/unit/combat/test_mixed_initial_trace.gd::test_mixed_terrain_and_occupied_target_preserve_entire_initial_trace |  |
| ACC-M10-INIT-C17 | 援军扫描：原70记录域、活动、未停泊、非主角，切比雪夫距离≤2；扩展槽不混入 | 1,2,6 | covered | tests/unit/combat/test_support.gd::test_chebyshev_distance_two_includes_diagonal_three_is_out |  |
| ACC-M10-INIT-C18 | 援军选择：主角海盗拒绝；排除双方提督；人物所链舰队余数≥5；同国先防守后攻击 | 1,3 | covered | tests/unit/combat/test_support.gd::test_same_nation_prefers_defender_and_uses_person_linked_fleet |  |
| ACC-M10-INIT-C19 | 援军提示按选中顺序等待且先于全部初始化随机；等待中读档替换终止初始化 | 1,4,5 | covered | tests/unit/combat/test_support_flow.gd::test_service_support_wait_precedes_initialization_and_replacement_stops_build<br>tests/unit/combat/test_support_flow.gd::test_support_wait_preserves_selection_order_and_nested_names |  |
| ACC-M10-INIT-C20 | 援军提示等待（199AB）的间接UI随机消费 | 4 | covered | tests/unit/combat/test_support_flow.gd::test_support_wait_preserves_selection_order_and_nested_names |  |
| ACC-M10-INIT-C21 | 悬空船/人物/型号引用拒绝整场初始化，且不以少一次随机伪造有效战斗 | 1,4 | covered | tests/unit/combat/test_projection.gd::test_dangling_unit_is_rejected_without_skipping_random_draws |  |
| ACC-M10-INIT-C22 | 无效入口（同队、玩家不在任一侧）在随机与写入前拒绝 | 1 | covered | tests/unit/combat/test_combat_service.gd::test_invalid_setup_rejects_before_random_or_state_write |  |
| ACC-M10-INIT-C23 | 极边/跨缝6×6地形样本落在活动72窗外时仍开战，越窗格按真实世界格取（产品差异） | 2,6 | covered | tests/unit/combat/test_battle_terrain_sampler.gd::test_map_top_rows_are_land_sentinel<br>tests/unit/combat/test_battle_terrain_sampler.gd::test_strip_seam_outside_window_uses_world_tiles<br>tests/unit/combat/test_battle_terrain_sampler.gd::test_world_wraps_east_west |  |
| ACC-M10-INIT-C24 | 舰队实力写入fleet+28与初始化随机均先于个人/公共A1 | 3,4,5 | covered | tests/unit/combat/test_result_seams.gd::test_strength_commit_and_initial_random_precede_a1_hook |  |
| ACC-M10-INIT-C25 | 初始化只建临时BattleState：世界状态与日历逐字段不变，单位为副本 | 3,5 | covered | tests/unit/combat/test_projection.gd::test_initialization_uses_uid_copies_and_units_before_wind_and_deployment |  |
| ACC-M10-INIT-C26 | 战斗状态不进存档：海战结束后清空临时状态，无新增合法存档入口 | 7 | covered | tests/unit/combat/test_combat_service.gd::test_full_service_runs_one_round_then_night_and_clears_transient_state |  |
| ACC-M10-INIT-C27 | 援军提示文案779/780及嵌套援军姓名引用 | 6 | covered | tests/unit/combat/test_support_flow.gd::test_support_wait_preserves_selection_order_and_nested_names |  |
| ACC-M10-INIT-C28 | bit20在全程序无读者（上游全局不存在性候选） | 3 | blocked | — | 研究只核了生产与覆盖，未证明全程序无读者；实现保留旗舰OR20写入，不据此删除任何读取。见 #152。 |
| ACC-M10-INIT-C29 | 未活动槽+17残留值 | 3 | not_applicable | — | 现代投影不为未活动描述符建单位节点，不存在可读的残留字节；原版残留只在资格判定后被消费，属内存布局而非玩法语义。 |

## ACC-M10-RESULT

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M10-RESULT-C01 | 结果生产：A075非零保留；主队0先于1测旗舰；玩家方不可行动5/敌4，离脱减2为3/2；不要求全灭 | 1,2 | covered | tests/unit/combat/test_player_commands.gd::test_retreat_only_sets_exit_and_clears_opposing_enabled_locks<br>tests/unit/combat/test_result_seams.gd::test_producer_tests_main_flagships_in_order_and_keeps_nonzero_result |  |
| ACC-M10-RESULT-C02 | 夜间（tick≥63）结束为结果1，由TM4追已耗时隙 | 1,5 | covered | tests/unit/combat/test_battle_rounds.gd::test_night_exit_precedes_input_and_primary_zero_precedes_primary_one<br>tests/unit/combat/test_combat_service.gd::test_full_service_runs_one_round_then_night_and_clears_transient_state |  |
| ACC-M10-RESULT-C03 | 结果0..9逐码终局文案、剩弹回写与临时日志边界（0/4/6胜、1平、2仅名声、3/9败） | 1,6 | covered | tests/unit/combat/test_outcomes.gd::test_all_result_codes_keep_terminal_and_log_boundaries |  |
| ACC-M10-RESULT-C04 | 结果8跳过终局显示/名声/战利品，但仍跑偶数码外交、舰队重算与两组A2 | 1,4 | covered | tests/unit/combat/test_diplomacy.gd::test_cancel_code_eight_still_consumes_diplomacy_in_order<br>tests/unit/combat/test_outcome_integrated.gd::test_eight_runs_even_diplomacy_and_both_real_a2_banks<br>tests/unit/combat/test_outcomes.gd::test_cancel_eight_releases_lost_ship_and_preserves_identity |  |
| ACC-M10-RESULT-C05 | 结果5/7：剩弹回写后G=1A终止，不失船释放、不外交、不A2、不抽随机 | 1,4 | covered | tests/unit/combat/test_outcome_integrated.gd::test_five_and_seven_stop_before_diplomacy_and_a2<br>tests/unit/combat/test_outcomes.gd::test_defeat_does_not_release_ship_or_run_post_hook |  |
| ACC-M10-RESULT-C06 | A075>9走默认分支、结果0走默认胜利分支 | 2 | not_applicable | — | 现代实现只由ResultRules/单挑/战前三个生产者给出0..9，没有能写出>9的自然路径；研究也声明默认分支不是正常生产路径，属MOD10:LIMIT:PLATFORM_BAD_STATE。 |
| ACC-M10-RESULT-C07 | 清算顺序：剩弹→失船/经验→终局→外交→重算解散→公共A2→个人A2→对手末尾台词（V63清时） | 1 | covered | tests/unit/combat/test_outcome_integrated.gd::test_eight_runs_even_diplomacy_and_both_real_a2_banks<br>tests/unit/combat/test_outcomes.gd::test_all_result_codes_keep_terminal_and_log_boundaries |  |
| ACC-M10-RESULT-C08 | 剩弹按有符号WORD回写 | 2,3 | covered | tests/unit/combat/test_release_fields.gd::test_cleanup_ammunition_converts_signed_word_before_writeback |  |
| ACC-M10-RESULT-C09 | 经验：偶数码对有效船长 s16(base)/5 向0截断（FFFF→0、8000→-6553）；奇数码无；不活动槽改为释放 | 1,2 | covered | tests/unit/combat/test_result_seams.gd::test_experience_uses_signed_word_basis_truncated_toward_zero_for_even_codes<br>tests/unit/combat/test_result_seams.gd::test_inactive_player_slot_is_released_instead_of_awarded |  |
| ACC-M10-RESULT-C10 | G门：结算中读档/上下文替换立即停止，不向新状态提交 | 1,3 | covered | tests/unit/combat/test_battle_rounds.gd::test_context_replacement_from_event_stops_before_experience_and_ammo |  |
| ACC-M10-RESULT-C11 | 名声：先回绕再封顶，两种等级上限；结果2只给名声 | 2 | covered | tests/unit/combat/test_diplomacy.gd::test_fame_wrap_precedes_cap_and_uses_two_distinct_level_caps |  |
| ACC-M10-RESULT-C12 | 外交分类次序与许可证门 | 1 | covered | tests/unit/combat/test_diplomacy.gd::test_classification_order_and_permit_gate |  |
| ACC-M10-RESULT-C13 | 友好度整数比与同国双扣 | 2 | covered | tests/unit/combat/test_diplomacy.gd::test_friendship_integer_ratios_and_same_nation_double_debit |  |
| ACC-M10-RESULT-C14 | 外交随机按绑定顺序；奇数码无外交写入与随机 | 4 | covered | tests/unit/combat/test_diplomacy.gd::test_cancel_code_eight_still_consumes_diplomacy_in_order<br>tests/unit/combat/test_diplomacy.gd::test_odd_outcome_has_no_diplomatic_writes_or_random |  |
| ACC-M10-RESULT-C15 | 同国流放：改国籍不改亲密度，只重置公共剧情 | 3 | covered | tests/unit/combat/test_diplomacy.gd::test_same_nation_exile_changes_nationality_not_affinity_and_resets_only_public |  |
| ACC-M10-RESULT-C16 | 非玩家解散：条件或结果6时只处理负责人、R42一次、不删人物/实例/节点 | 1,3,4 | covered | tests/unit/combat/test_battle_writes.gd::test_disband_preserves_entities_and_rejects_missing_fleet<br>tests/unit/combat/test_loot_flow.gd::test_code_six_disbands_only_admiral_preserving_entities_and_one_r42 |  |
| ACC-M10-RESULT-C17 | 结果9：world40清且目标非7才返港，返港失败诊断 | 1 | covered | tests/unit/combat/test_outcome_integrated.gd::test_nine_checks_both_return_home_gates_and_diagnoses_failure |  |
| ACC-M10-RESULT-C18 | 战前路由：A1取消/读档置8，V63跳过遭遇对话，公共匹配换开场文案；初始化随机先于A1 | 1,4 | covered | tests/unit/combat/test_combat_service.gd::test_pre_f8_occurs_after_initial_random_but_before_dialogue<br>tests/unit/combat/test_result_seams.gd::test_pre_battle_routes_cancel_load_skip_and_public_match |  |
| ACC-M10-RESULT-C19 | 攻击方遭遇对话：非商船无随机；商船按1.5倍严格比较并可接受/拒绝；防守方开场嵌套姓名 | 1,2,6 | covered | tests/unit/combat/test_pre_battle.gd::test_intro_resolves_nested_names_and_uses_players_country_for_819<br>tests/unit/combat/test_pre_battle.gd::test_merchant_strict_strength_and_rejected_offer_returns_to_battle<br>tests/unit/combat/test_pre_battle.gd::test_nonmerchant_attacker_dialogue_has_no_random |  |
| ACC-M10-RESULT-C20 | 防守方三选取消默认交战且不抽随机 | 1,4 | covered | tests/unit/combat/test_pre_battle.gd::test_defender_cancel_defaults_to_fight_without_rng |  |
| ACC-M10-RESULT-C21 | 逃跑：一次R150，Luck+航海严格大于才置3 | 2,4 | covered | tests/unit/combat/test_pre_battle.gd::test_flee_uses_one_r150_and_strict_comparison |  |
| ACC-M10-RESULT-C22 | 投降：国家留2/3钱与货、海盗1000/10000门槛货清零，置9且无随机 | 1,2 | covered | tests/unit/combat/test_pre_battle.gd::test_surrender_commits_goods_and_money_with_no_random<br>tests/unit/combat/test_pre_battle.gd::test_surrender_money_and_signed_goods_boundaries |  |
| ACC-M10-RESULT-C23 | 低忠诚离队：战前实力差门含等号、只扫非旗舰非主角且忠诚<40；文案787+偏移/791；R54+3港；实体保留 | 1,2,4,6 | covered | tests/unit/combat/test_result_seams.gd::test_low_loyalty_departure_text_release_and_single_port_draw<br>tests/unit/combat/test_result_seams.gd::test_loyalty_forty_stays_and_pre_battle_gap_gate_is_inclusive |  |
| ACC-M10-RESULT-C24 | 俘获候选：只敌主队、耐久≠0且在逻辑视窗；无船员/命令门；货物总数按全部存活船 | 1,2 | covered | tests/unit/combat/test_loot_flow.gd::test_goods_total_counts_all_survivors_but_only_visible_candidates<br>tests/unit/combat/test_loot_rules.gd::test_candidates_include_crewless_and_ignore_orders_but_use_saved_viewport |  |
| ACC-M10-RESULT-C25 | 金币u16(F24+1)*100无符号加；物品袋<20且敌role80清取首件不清源；满袋不阻金币 | 1,2 | covered | tests/unit/combat/test_battle_items.gd::test_first_empty_slot_only_and_no_random_consumption<br>tests/unit/combat/test_battle_items.gd::test_full_original_twenty_slots_does_not_write_extension_slot<br>tests/unit/combat/test_battle_items.gd::test_invalid_id_is_rejected_without_mutation<br>tests/unit/combat/test_loot_flow.gd::test_classic_prize_combines_gold_and_item_only_after_successful_transfer<br>tests/unit/combat/test_loot_flow.gd::test_full_capture_quota_still_consumes_pool_random_and_keeps_gold<br>tests/unit/combat/test_loot_rules.gd::test_cash_word_increment_and_unsigned_money_wrap |  |
| ACC-M10-RESULT-C26 | 货物：已有货s16数量*E/T、余数丢弃；无货先R2再商船类别、R10稀有R7+26/普通R6+10、/4再/5 | 2,4 | covered | tests/unit/combat/test_loot_rules.gd::test_goods_split_discards_remainder_and_uses_signed_quantity<br>tests/unit/combat/test_result_seams.gd::test_generated_rare_goods_pool_draw_order_and_dos_supply_width<br>tests/unit/combat/test_result_seams.gd::test_generation_gate_r2_precedes_merchant_class_and_common_branch |  |
| ACC-M10-RESULT-C27 | 补给DOS宽度：free=u16(容量-弹-货份)，u16(系数*free)//100，非完整乘积 | 2 | covered | tests/unit/combat/test_loot_rules.gd::test_dos_low_product_precedes_supply_division<br>tests/unit/combat/test_result_seams.gd::test_generated_rare_goods_pool_draw_order_and_dos_supply_width<br>tests/unit/combat/test_result_seams.gd::test_supply_product_and_pool_accumulation_wrap_unsigned_word |  |
| ACC-M10-RESULT-C28 | 货池累加按u16回绕 | 2 | covered | tests/unit/combat/test_result_seams.gd::test_supply_product_and_pool_accumulation_wrap_unsigned_word |  |
| ACC-M10-RESULT-C29 | 俘获名额K=min(E,空闲船长,10-活动)：无船长不开选择器、满配额仍抽货池、满实例池不消耗身份 | 1,2,4 | covered | tests/unit/combat/test_battle_writes.gd::test_full_instance_pool_does_not_consume_identity_or_change_captain<br>tests/unit/combat/test_capture_flow.gd::test_no_free_captain_does_not_open_picker_or_consume_rng<br>tests/unit/combat/test_loot_flow.gd::test_full_capture_quota_still_consumes_pool_random_and_keeps_gold |  |
| ACC-M10-RESULT-C30 | 俘获提交：复制源船状态，crew=min(trunc(s16/10),s16舱位)，清补给、瞭望25/航行50、健康60；源船不移除 | 2,3 | covered | tests/unit/combat/test_battle_writes.gd::test_capture_copies_source_without_deleting_enemy_and_rejects_full_slot<br>tests/unit/combat/test_capture_flow.gd::test_capture_commits_before_name_retries_and_preserves_source |  |
| ACC-M10-RESULT-C31 | 命名重试直到成功，命名前已提交不回滚 | 1 | covered | tests/unit/combat/test_capture_flow.gd::test_capture_commits_before_name_retries_and_preserves_source |  |
| ACC-M10-RESULT-C32 | 俘获取消：559是退出/否返回；已提交的金钱、物品、船与货池随机不回滚 | 1,4 | covered | tests/unit/combat/test_capture_flow.gd::test_cancel_confirmation_leaves_all_entities_unchanged<br>tests/unit/combat/test_loot_flow.gd::test_capture_cancel_does_not_undo_earlier_pool_random |  |
| ACC-M10-RESULT-C33 | 货物分配退出：九WORD按u16求和，0提示219否则211；否继续、是丢弃余货不写状态 | 1,2,6 | covered | tests/unit/combat/test_loot_flow.gd::test_full_capture_quota_still_consumes_pool_random_and_keeps_gold<br>tests/unit/combat/test_result_seams.gd::test_cargo_cancel_prompt_uses_wrapped_nine_word_sum_and_no_resumes |  |
| ACC-M10-RESULT-C34 | 允许边界的存档往返：俘获/重用实例新uid、写入边界、有符号货物与交货记录 | 7 | covered | tests/unit/combat/test_battle_world_writes.gd::test_goods_signed_boundaries_roundtrip_through_store<br>tests/unit/combat/test_battle_writes.gd::test_write_boundaries_match_schema_and_roundtrip<br>tests/unit/combat/test_capture_flow.gd::test_reused_empty_instance_gets_new_uid_and_roundtrips_without_aliases<br>tests/unit/combat/test_m3e_boundaries.gd::test_inventory_captain_cannot_turn_delivery_record_into_invalid_save<br>tests/unit/combat/test_release_fields.gd::test_loot_signed_goods_writeback_survives_store_roundtrip |  |
| ACC-M10-RESULT-C35 | 战斗写回入口逐字段校验，非法uid/字段整条拒绝不部分写 | 1,3 | covered | tests/unit/combat/test_battle_world_writes.gd::test_fame_friendliness_and_fleet_reject_partial_writes<br>tests/unit/combat/test_battle_world_writes.gd::test_goods_word_and_home_action_have_no_partial_invalid_uid_write<br>tests/unit/combat/test_battle_world_writes.gd::test_relation_lookup_and_pair_write_validate_both_sides<br>tests/unit/combat/test_battle_writes.gd::test_inventory_and_person_commit_validate_all_fields<br>tests/unit/combat/test_battle_writes.gd::test_ship_uid_and_field_bounds_reject_without_partial_write<br>tests/unit/combat/test_release_fields.gd::test_goods_commit_rejects_entire_invalid_record |  |
| ACC-M10-RESULT-C36 | 失船释放保留实体与名字，之后购买/剧本预约按同一实例回收并退役旧身份 | 3,7 | covered | tests/unit/combat/test_release_fields.gd::test_release_preserves_entities_names_and_navigation_byte<br>tests/unit/combat/test_release_fields.gd::test_release_then_purchase_retires_old_identity_and_store_roundtrips<br>tests/unit/combat/test_release_fields.gd::test_release_then_script_reserve_uses_same_instance_reclamation |  |
| ACC-M10-RESULT-C37 | 持久航海日志写入（海战结果条目与模板） | 6,7 | covered | tests/flows/test_voyage_log.gd::test_battle_results_log_opponent_slot_and_result_before_message<br>tests/flows/test_voyage_log.gd::test_cancel_eight_writes_no_log |  |
| ACC-M10-RESULT-C38 | 海战计时：结束后经TM4 finish_battle追已耗时隙，读档替换不追旧状态 | 5 | covered | tests/unit/combat/test_combat_service.gd::test_full_service_runs_one_round_then_night_and_clears_transient_state<br>tests/unit/combat/test_combat_service.gd::test_started_listener_replacement_does_not_touch_new_state_or_call_ui |  |
| ACC-M10-RESULT-C39 | 接缝：缺economy只诊断一次不写；缺fleet保留已提交金币且不抽货池；缺world货池空、缺fleet俘获/分配拒绝 | 1,3,4 | covered | tests/unit/combat/test_result_seams.gd::test_loot_without_economy_reports_once_and_writes_nothing<br>tests/unit/combat/test_result_seams.gd::test_loot_without_fleet_keeps_committed_gold_and_skips_pool_random<br>tests/unit/combat/test_result_seams.gd::test_pool_without_world_and_capture_or_cargo_without_fleet_are_rejected |  |
| ACC-M10-RESULT-C40 | 接缝：缺world时外交/名声/重算解散跳过且不抽随机；缺story仍完成清算；缺fleet不回写剩弹 | 1,3,4 | covered | tests/unit/combat/test_result_seams.gd::test_ammo_writeback_without_fleet_reports_and_leaves_inventory<br>tests/unit/combat/test_result_seams.gd::test_diplomacy_and_cleanup_without_world_skip_random_and_writes<br>tests/unit/combat/test_result_seams.gd::test_outcome_without_story_finishes_settlement_and_reports_once |  |
| ACC-M10-RESULT-C41 | 接缝：缺story时战前仍进遭遇对话；投降缺economy/fleet取消且不写 | 1,3 | covered | tests/unit/combat/test_result_seams.gd::test_pre_battle_without_story_still_runs_dialogue_and_surrender_needs_services |  |

## ACC-M11-APP

- `tests/flows/app/test_battle_defeat_ending.gd`
- `tests/flows/app/test_city_cancel.gd`
- `tests/flows/app/test_ending_flow.gd`
- `tests/flows/app/test_game_session.gd`
- `tests/flows/app/test_new_game_flow.gd`
- `tests/flows/app/test_options_flow.gd`
- `tests/flows/app/test_rc47_b2_defeat.gd`
- `tests/flows/app/test_services.gd`
- `tests/flows/app/test_title_flow.gd`
- `tests/game/test_ending_cutscene.gd`
- `tests/game/test_ending_view.gd`
- `tests/game/test_shutdown.gd`
- `tests/unit/test_app_settings.gd`
- `tests/unit/test_app_settings_backend.gd`
- `tests/unit/test_m4c_settings.gd`
- `tools/tests/test_ending.py`

## ACC-M11-PARENT

- `tests/flows/app/test_interaction.gd`

## ACC-M11-PERSIST

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M11-PERSIST-C01 | 开始菜单Load：四入口资格与失败/取消后继续 | 1,3,6,7 | covered | tests/flows/app/test_m5d_persist_entries.gd::test_title_load_corrupt_cancel_and_unwired_backend_return_to_title<br>tests/flows/app/test_m5d_persist_entries.gd::test_title_load_failure_decline_cancel_then_confirmed_adopt |  |
| ACC-M11-PERSIST-C02 | Options Save：许可保存点、取消与已提交状态边界 | 1,3,4,5,7 | covered | tests/flows/app/test_m5d_persist_entries.gd::test_options_save_cancel_decline_then_confirmed_write_keeps_state<br>tests/flows/app/test_m5d_persist_entries.gd::test_options_save_rejects_outside_save_point_and_reports_write_failure |  |
| ACC-M11-PERSIST-C03 | Options Load：失败保留与采用后日期/资源恢复 | 1,3,4,5,7 | covered | tests/flows/app/test_m5d_persist_entries.gd::test_options_load_failure_decline_then_adopt_restores_date_and_resources |  |
| ACC-M11-PERSIST-C04 | 中文六F4：746后取消保存仍按原参数演出 | 1,3,4,6 | covered | tests/flows/app/test_ending_flow.gd::test_six_main_routes_save_cancel_still_play_then_return_without_rng_draws |  |
| ACC-M11-PERSIST-C05 | 结局保存No重选/Yes写入、读回状态与港口继续点 | 1,3,5,7 | covered | tests/flows/app/test_ending_flow.gd::test_ending_save_no_reselect_then_yes_preserves_state_and_resume_point |  |
| ACC-M11-PERSIST-C06 | 结局保存写入失败：提示一次后继续演出 | 1,3,6,7 | covered | tests/flows/app/test_ending_flow.gd::test_ending_save_failure_reports_once_and_still_continues |  |
| ACC-M11-PERSIST-C07 | F4展开与重复战后/战略时隙上抛不再写状态 | 1,3,4,5 | covered | tests/flows/app/test_ending_flow.gd::test_f4_battle_unwind_does_not_catch_up_or_write_after_snapshot<br>tests/flows/app/test_ending_flow.gd::test_strategic_catchup_stops_at_first_f4_without_later_slots |  |
| ACC-M11-PERSIST-C08 | 0F保存机会、只清02保留40、原籍175D与现代收尾 | 1,3,6,7 | covered | tests/flows/app/test_ending_flow.gd::test_duke_masks_and_bound_extra_then_modern_career_card |  |
| ACC-M11-PERSIST-C09 | 0F改国籍主角：保存后照样显示175D授爵五句再现代收尾 | 1,3,6 | covered | tests/flows/app/test_ending_flow.gd::test_duke_changed_nationality_still_shows_original_extra |  |
| ACC-M11-PERSIST-C10 | 现代进港自动存档独占自动槽并保持十手动槽及GameState不变 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_port_autosave_preserves_manual_slots_and_state |  |
| ACC-M11-PERSIST-C11 | 三类无效自动槽的状态、菜单标签与轮换一致 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_auto_invalid_reason_matrix_memory_and_real_files |  |
| ACC-M11-PERSIST-C12 | 无效旧auto原件和备份保留且不出现在列表 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_invalid_legacy_reason_matrix_keeps_source_and_backup |  |
| ACC-M11-PERSIST-C13 | auto1已存在时原件、备份和目标都保持 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_existing_auto_one_keeps_all_legacy_bytes |  |
| ACC-M11-PERSIST-C14 | 迁移写入/读回/删auto失败保留原件与备份 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_migration_fault_stages_preserve_both_original_files |  |
| ACC-M11-PERSIST-C15 | 时间并列取前槽且手动槽不影响自动轮换 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_time_ties_slot_order_and_manual_bytes_are_unchanged |  |
| ACC-M11-PERSIST-C16 | 成功迁移保留孤立auto.bak，列表隐藏且不从孤立bak恢复 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_orphan_backup_remains_invisible_and_never_restores_auto |  |
| ACC-M11-PERSIST-C17 | 删除auto失败后重启仅重试删除，不再次写已校验auto1 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_delete_retry_is_idempotent_and_does_not_rewrite_auto_one |  |
| ACC-M11-PERSIST-C18 | 相同无效auto/auto1不能证明已迁移，原件继续保留 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_equal_but_invalid_target_does_not_authorize_source_delete |  |
| ACC-M11-PERSIST-C20 | 退休1016保留并新增一次保存机会，取消后仍进入只读生涯统计 | 1,3,4,5,7 | covered | tests/flows/app/test_ending_flow.gd::test_retirement_message_keeps_original_year_end_date_and_offers_save |  |
| ACC-M11-PERSIST-C21 | 统一presenter中采用新state后true或false都上抛LOAD，不重置新读档 | 1,3,4,5,6,7 | covered | tests/flows/app/test_ending_flow.gd::test_presenter_adopt_overrides_both_true_and_false_completion<br>tests/flows/app/test_ending_flow.gd::test_unbound_show_text_adopt_returns_load_and_preserves_new_state |  |
| ACC-M11-PERSIST-C22 | 真实文件系统后端上四个存档入口的读写与中断 | 1,3,6,7 | blocked | — | 需要桌面与移动真机的user目录文件系统后端实测（写入中途断电、存储满、权限拒绝）；无头测试只有内存后端故障注入，见真机清单。 |
| ACC-M11-PERSIST-C23 | 港内漫步手动存读档：写站位、照完整进港流程读回并放回原处，旧档从入口开始 | 1,3,4,6 | covered | tests/flows/app/test_city_save.gd::test_city_function_menu_load_hands_back_load_requested<br>tests/flows/app/test_city_save.gd::test_city_function_menu_saves_walk_position_without_time_or_random<br>tests/flows/app/test_city_save.gd::test_city_mark_must_pair_with_city_resume_point<br>tests/flows/app/test_city_save.gd::test_city_save_load_roundtrip_restores_position_after_full_entry<br>tests/flows/app/test_city_save.gd::test_city_suspend_records_walk_position<br>tests/flows/app/test_city_save.gd::test_legacy_port_save_without_city_field_starts_at_entrance<br>tests/flows/app/test_city_save.gd::test_rejected_city_mark_stays_at_entrance<br>tests/flows/app/test_city_save.gd::test_save_rejected_while_inside_facility |  |

## ACC-M12-F4

- `tests/flows/app/test_ending_flow.gd`

## ACC-M12-LEGACY

暂无文件级引用。

## ACC-M12-RESTORE

- `tests/unit/test_m5b_auto_boundaries.gd`
- `tests/unit/test_persist.gd`
- `tests/unit/test_user_dir_save.gd`

## ACC-M13-AUDIO

- `tests/flows/app/test_options_flow.gd`
- `tests/flows/test_original_sfx.gd`
- `tests/game/test_music_native_loop.gd`
- `tests/game/test_music_player.gd`
- `tests/game/test_music_protocol.gd`
- `tests/game/test_music_sea_duel.gd`
- `tests/game/test_original_sfx_player.gd`
- `tests/game/test_scene_music_fallback.gd`
- `tests/game/test_shutdown.gd`
- `tests/game/test_ui_sfx.gd`
- `tests/unit/test_app_settings.gd`
- `tests/unit/test_app_settings_backend.gd`
- `tests/unit/test_m4c_settings.gd`
- `tools/tests/test_sfx.py`
- `tools/tests/test_sfx_cli.py`
- `tools/tests/test_ui_sfx.py`

## ACC-M13-HELP

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M13-HELP-C01 | 现代帮助键名来自运行时输入映射，直接翻页页码正确 | 1,3,5,6,7 | covered | tests/game/test_a4_help_page.gd::test_controls_page_lists_current_device_bindings_at_both_sizes<br>tests/game/test_modern_help.gd::test_help_page_is_ui_only_with_runtime_key_names |  |
| ACC-M13-HELP-C02 | 移动偏好隐藏窗口项且保留音量/帮助，动画0立即 | 1,3,5,6,7 | covered | tests/game/test_m5b_preferences.gd::test_mobile_preferences_hide_windows_and_keep_volume_help |  |
| ACC-M13-HELP-C03 | 桌面尺寸边界归一、工程默认恢复及当前屏幕适配 | 1,3,5,6,7 | covered | tests/game/test_window_preferences.gd::test_null_size_resets_previous_size_and_fits_small_screen<br>tests/game/test_window_preferences.gd::test_oversize_restores_default_and_normalizes_owner_preference<br>tests/game/test_window_preferences.gd::test_valid_size_survives_and_fullscreen_keeps_normalized_null<br>tests/game/test_window_preferences.gd::test_window_preset_survives_json_restart_and_platform_normalization |  |
| ACC-M13-HELP-C04 | 帮助入口只在偏好且不增加原版标题/普通菜单项 | 1,3,5,6,7 | covered | tests/game/test_m5d_acc_help.gd::test_help_entry_exists_only_in_preferences_panel |  |
| ACC-M13-HELP-C05 | 帮助打开/翻页/关闭前后游戏状态及三个随机源不变 | 1,3,5,6,7 | covered | tests/game/test_m5d_acc_help.gd::test_help_open_page_close_keeps_state_and_three_rng_sources |  |
| ACC-M13-HELP-C06 | 键鼠/手柄/触屏及classic/modern布局可打开翻页关闭 | 1,3,5,6,7 | covered | tests/game/test_a4_help_page.gd::test_preferences_footer_has_help_button_named_help<br>tests/game/test_a4_help_page.gd::test_tabs_turn_pages_and_license_page_scrolls_by_whole_screen<br>tests/game/test_m5d_acc_help.gd::test_help_opens_pages_and_closes_on_every_input_path_and_layout |  |
| ACC-M13-HELP-C07 | 四组规则摘要与最新用户决定/研究出处逐条一致 | 1,3,5,6,7 | covered | tests/game/test_m5d_acc_help.gd::test_help_rule_summaries_match_sources_and_actual_constants |  |
| ACC-M13-HELP-C08 | 实体触屏与物理手柄上帮助两种布局的截图验收 | 1,3,5,6,7 | blocked | — | 需要Android/iOS真机触屏和物理手柄逐页截图，无头环境只能注入模拟事件，见真机清单。 |
| ACC-M13-HELP-C09 | 四页帮助文案的人工终审 | 1,3,5,6,7 | blocked | — | 全部帮助文案review=machine，措辞与繁体译文需负责人人工终审；测试只能校验数字与出处登记。 |

## ACC-M13-INPUT

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-M13-INPUT-C01 | classic/modern列表和表格行顺序、禁用行与空列表 | 1,2,6 | covered | tests/game/test_m5c_acc_input.gd::test_classic_plain_list_keeps_order_disabled_rows_and_empty_list<br>tests/game/test_m5c_acc_input.gd::test_classic_table_keeps_order_across_pages_disabled_rows_and_empty_table |  |
| ACC-M13-INPUT-C02 | 键盘上/下/空格确认、Esc取消与边界选择 | 1,2 | covered | tests/game/test_m5c_acc_input.gd::test_keyboard_down_and_up_follow_page_edges_and_stop_at_list_ends<br>tests/game/test_m5c_acc_input.gd::test_keyboard_up_down_wrap_confirm_and_cancel_keys |  |
| ACC-M13-INPUT-C03 | 鼠标点击和滚动、触屏滑动选择与44pt目标 | 1,2 | covered | tests/game/test_m5c_acc_input.gd::test_mouse_click_selects_clicked_row_and_wheel_pages_with_clamp<br>tests/game/test_m5c_acc_input.gd::test_touch_swipe_threshold_direction_and_outside_start<br>tests/game/test_m5c_acc_input.gd::test_touch_tap_selects_row_and_targets_are_at_least_44pt |  |
| ACC-M13-INPUT-C04 | 手柄方向/确认/取消，长列表焦点可见 | 1,2 | covered | tests/game/test_a4_binding_page.gd::test_capture_rejects_conflict_and_wrong_device_then_accepts_free_key<br>tests/game/test_a4_binding_page.gd::test_fixed_cancel_keys_leave_capture_and_linked_rows_change_together<br>tests/game/test_a4_binding_page.gd::test_reopen_after_outer_hide_clears_stale_capture_without_writing_preferences<br>tests/game/test_a4_binding_page.gd::test_reset_asks_first_with_focus_on_no<br>tests/game/test_a4_binding_page.gd::test_table_lists_every_action_and_every_binding_at_both_sizes<br>tests/game/test_m5c_pad_focus.gd::test_held_dpad_repeats_focus_moves_and_stops_on_release<br>tests/game/test_m5c_pad_focus.gd::test_held_stick_repeats_and_dead_zone_releases<br>tests/game/test_m5c_pad_focus.gd::test_long_menu_scroll_follows_focus<br>tests/game/test_m5c_pad_focus.gd::test_long_table_follows_focus_across_pages_with_dpad<br>tests/game/test_r6_invalid_keycodes.gd::test_reserved_special_gap_and_invalid_unicode_are_rejected_without_formatting_them<br>tests/game/test_r6_invalid_keycodes.gd::test_unknown_logical_key_in_json_restores_default_confirm_and_warns<br>tests/game/test_r6_invalid_keycodes.gd::test_unknown_physical_key_in_json_restores_default_confirm_and_warns<br>tests/game/test_r6_rebinding.gd::test_corrupt_modifier_only_preference_falls_back_instead_of_trapping_confirm<br>tests/game/test_r6_rebinding.gd::test_modified_key_is_distinct_from_an_existing_plain_binding<br>tests/game/test_r6_rebinding.gd::test_rebound_menu_confirm_blocks_old_native_ui_accept<br>tests/game/test_r6_rebinding.gd::test_rebound_native_events_reach_city_sea_and_combat_handlers<br>tests/game/test_r6_review1_input.gd::test_default_keyboard_bindings_are_not_rejected_as_new_conflicts<br>tests/game/test_r6_review1_input.gd::test_direction_shared_key_rebind_keeps_number_and_keypad_defaults<br>tests/game/test_r6_review1_input.gd::test_each_modifier_is_part_of_identity_and_retained_shortcuts_still_conflict<br>tests/game/test_r6_review1_input.gd::test_old_v5_logical_preferences_keep_their_identity_after_json_restore<br>tests/game/test_r6_review1_native_buttons.gd::test_ending_card_keeps_focus_but_accepts_only_mapped_q_once<br>tests/game/test_r6_review1_native_buttons.gd::test_text_continue_is_pointer_only_and_uses_mapped_q_once<br>tests/game/test_r6_review1_quit.gd::test_modified_confirm_requires_exact_chord_without_extra_shift<br>tests/game/test_r6_review1_quit.gd::test_yes_focus_ignores_old_enter_space_and_new_q_answers_true_once |  |
| ACC-M13-INPUT-C05 | 信息窗键鼠/手柄/触屏关闭，格式化嵌套TextRef | 1,6 | covered | tests/game/test_m5c_acc_input.gd::test_info_window_closes_on_all_four_devices_without_answering_early<br>tests/game/test_m5c_acc_input.gd::test_info_window_formats_nested_text_ref_on_every_device |  |
| ACC-M13-INPUT-C06 | 物品选择器空袋/满袋/重复物品、禁用项及取消 | 1,2,6 | covered | tests/game/test_m5c_acc_input.gd::test_item_picker_cancel_leaves_no_selection_and_can_reopen<br>tests/game/test_m5c_acc_input.gd::test_item_picker_duplicate_rows_and_disabled_items<br>tests/game/test_m5c_acc_input.gd::test_item_picker_empty_bag_cancels_on_every_device<br>tests/game/test_m5c_acc_input.gd::test_item_picker_full_bag_pages_and_selects_last_extension_item |  |
| ACC-M13-INPUT-C07 | choose每wait_units按序消费R100；panel零随机并诊断 | 4 | covered | tests/flows/app/test_ui_wait_matrix.gd::test_choose_consumes_one_main_r100_per_wait_unit_for_every_menu_kind<br>tests/flows/app/test_ui_wait_matrix.gd::test_consecutive_chooses_accumulate_draws_in_call_order<br>tests/flows/app/test_ui_wait_matrix.gd::test_panels_never_consume_for_any_wait_units_and_always_diagnose |  |
| ACC-M13-INPUT-C08 | 面板等待不推进模拟时间，宿主动画与输入独立 | 3,5 | covered | tests/game/test_m5c_acc_input_session.gd::test_panel_wait_does_not_advance_simulated_time<br>tests/game/test_m5c_acc_input_session.gd::test_selection_wait_draws_rng_but_never_calendar_and_clock_is_independent |  |
| ACC-M13-INPUT-C09 | 界面挂起期间重绑会话不写旧新状态、不重复恢复 | 3,7 | covered | tests/game/test_m5c_acc_input_session.gd::test_resume_clears_own_protection_once_and_rebind_does_not_rewrite<br>tests/game/test_m5c_acc_input_session.gd::test_suspend_during_ui_wait_then_session_rebind_writes_nothing_and_resumes_once |  |
| ACC-M13-INPUT-C10 | 中文菜单/窗口文案外键与英文差异逐项绑定 | 6 | covered | tests/game/test_menu_text_bindings.gd::test_every_oracle_menu_key_exists_and_resolves_to_oracle_text_id_in_both_locales<br>tests/game/test_menu_text_bindings.gd::test_game_has_no_menu_key_missing_from_oracle<br>tests/game/test_menu_text_bindings.gd::test_menu_entries_follow_entry_order_and_commands_match_menu_index<br>tests/game/test_menu_text_bindings.gd::test_oracle_has_no_problems_and_summary_matches_rows |  |
| ACC-M13-INPUT-C11 | 键盘/手柄/鼠标/ScreenTouch四设备选中501并通过各自返回方式取消 | 1,2 | covered | tests/game/test_shared_widgets_inputs.gd::test_all_four_devices_select_preserve_option_id_and_cancel |  |
| ACC-M13-INPUT-C12 | 0/1/页容量/页容量+1边界不漏行，末页选值保留，页码上下界夹取 | 1,2 | covered | tests/game/test_shared_widgets_inputs.gd::test_zero_one_full_page_and_one_more_do_not_drop_rows |  |
| ACC-M13-INPUT-C13 | InfoWindow手柄确认只展开完整长文本，B取消关闭，不误发选择 | 1,6 | covered | tests/game/test_shared_widgets_inputs.gd::test_info_window_can_browse_long_fields_without_answering |  |
| ACC-M13-INPUT-C14 | Table/Item/Info/Save四MenuSpec按对应组件分派，Save保留SaveSlotList | 1 | covered | tests/game/test_shared_widgets_inputs.gd::test_menu_subclasses_dispatch_without_replacing_save_slot_list |  |
| ACC-M13-INPUT-C15 | PageDown/手柄肩键/鼠标滚轮/ScreenTouch滑动翻页，不误提交行 | 1,2 | covered | tests/game/test_shared_widgets_inputs.gd::test_page_keys_controller_wheel_and_touch_swipe_never_submit_rows |  |
| ACC-M13-INPUT-C16 | 手柄/键盘跳过首尾禁用行，全禁用行不能Space提交 | 1,2 | covered | tests/game/test_shared_widgets_inputs.gd::test_disabled_first_last_and_all_rows_are_skipped |  |
| ACC-M13-INPUT-C17 | ItemMenuSpec.fields详情与佩戴/使用同一次choose显示，仅确认后回答 | 1,6 | covered | tests/game/test_shared_widgets_inputs.gd::test_item_details_and_actions_share_one_choose_without_extra_answer |  |
| ACC-M13-INPUT-C18 | classic/modern×设备1/2/3×80/100/125/150共24窄窗组合，44pt触控与面板边界 | 2 | covered | tests/game/test_shared_widgets_scale.gd::test_touch_targets_and_long_text_in_all_scale_layout_combinations |  |
| ACC-M13-INPUT-C19 | 固定可用区域100→150%缩放刷新减少页行数且行高至少72px | 2 | covered | tests/game/test_shared_widgets_scale.gd::test_scale_refresh_recomputes_page_capacity_without_viewport_resize |  |
| ACC-M13-INPUT-C20 | 窄窗InfoWindow跨页保留完整嵌套TextRef与65535按%d显示-1，浏览不回答 | 2,6 | covered | tests/game/test_shared_widgets_scale.gd::test_info_window_preserves_long_nested_text_in_narrow_scroll_area |  |
| ACC-M13-INPUT-C21 | 城市/海上旧视图释放或替换后只清旧等待，不访问失效对象或清新视图等待 | 1,3 | covered | tests/game/test_input_view_lifetime.gd::test_city_replacement_clears_original_wait_only<br>tests/game/test_input_view_lifetime.gd::test_freed_city_view_is_not_accessed_after_await_returns<br>tests/game/test_input_view_lifetime.gd::test_freed_sea_view_is_not_accessed_after_await_returns<br>tests/game/test_input_view_lifetime.gd::test_sea_replacement_clears_original_wait_only |  |
| ACC-M13-INPUT-C22 | panel/只读表零消费，选择表和物品选择按wait_units累计消费 | 4 | covered | tests/flows/app/test_panel_wait.gd::test_panels_are_unproved_wait_but_selectors_keep_menu_draws |  |
| ACC-M13-INPUT-C23 | 海上/与KP_DIVIDE及padBACK发info，城市忽略；+等原键保留menu映射 | 1,6 | covered | tests/game/test_travel_input.gd::test_information_slash_keypad_and_back_pad_open_sidebar_rows |  |
| ACC-M13-INPUT-C24 | 信息按钮默认隐藏、启用后发info_requested且满足触控目标，再禁用隐藏 | 1,2 | covered | tests/game/test_sea_overlay.gd::test_info_button_visibility_and_touch_target |  |
| ACC-M13-INPUT-C25 | 30行列表禁用首行、翻页焦点与选值101保持 | 1,2 | covered | tests/game/test_shared_widgets.gd::test_disabled_rows_and_paging_preserve_values |  |
| ACC-M13-INPUT-C26 | 空列表无行，只读行确认仅更新详情不发answered | 1,2 | covered | tests/game/test_shared_widgets.gd::test_empty_and_readonly_table_do_not_select_rows |  |
| ACC-M13-INPUT-C27 | 实际海上视图（Hd2dSeaView）request_input等待经/输入返回SeaCommand.info且完整游戏状态不变 | 1,3,4 | covered | tests/game/test_c1hd_sea_info.gd::test_information_action_crosses_actual_sea_view_wait_without_movement |  |
| ACC-M13-INPUT-C28 | 实体触屏点击、滑动与44pt目标在真机上的手感 | 2 | blocked | — | 实体触屏（真机手指、多点触控、系统手势）无法在无头环境验证，列入 M8 真机清单。 |
| ACC-M13-INPUT-C29 | modern布局列表和表格行顺序、禁用行与空列表 | 1,2,6 | blocked | — | modern 布局的列表/表格专属实现与行序、禁用行、空列表矩阵尚未落地，当前 GameUi.layout 仅影响面板位置；待 modern 布局确定后补测。 |

## ACC-M13-NAME

- `tests/game/test_name_entry.gd`
- `tests/game/test_original_name_export.gd`
- `tests/game/test_original_name_tables.gd`
- `tests/unit/test_name_parts.gd`
- `tools/tests/test_extensible_schema.py`
- `tools/tests/test_optional_port_name.py`
- `tools/tests/test_original_name_export.py`

## ACC-M13-PRESENT

- `tests/flows/fleet/test_fleet_look.gd`
- `tests/flows/test_dialog_portrait_batch2.gd`
- `tests/game/test_battle_boarding_fx.gd`
- `tests/game/test_battle_camera_follow.gd`
- `tests/game/test_battle_grid_art.gd`
- `tests/game/test_battle_grid_navigation.gd`
- `tests/game/test_battle_hud_crew_capacity.gd`
- `tests/game/test_battle_look.gd`
- `tests/game/test_battle_sfx_sync.gd`
- `tests/game/test_battle_ship_presence.gd`
- `tests/game/test_battle_ship_wear.gd`
- `tests/game/test_battle_sink_fx.gd`
- `tests/game/test_battle_terrain_cache.gd`
- `tests/game/test_battle_terrain_compute_args.gd`
- `tests/game/test_battle_terrain_leak.gd`
- `tests/game/test_battle_weather.gd`
- `tests/game/test_c1hd_battle_duel.gd`
- `tests/game/test_c1hd_battle_flow.gd`
- `tests/game/test_c1hd_battle_host.gd`
- `tests/game/test_c1hd_city_rules.gd`
- `tests/game/test_c1hd_duel_flow.gd`
- `tests/game/test_c1hd_sea_info.gd`
- `tests/game/test_c1hd_sea_rules.gd`
- `tests/game/test_city_walk_run.gd`
- `tests/game/test_codex_r4_story.gd`
- `tests/game/test_combat_view_host.gd`
- `tests/game/test_dialog_portrait.gd`
- `tests/game/test_duel_clash_menu.gd`
- `tests/game/test_duel_impact.gd`
- `tests/game/test_duel_status_text.gd`
- `tests/game/test_duel_sword_trail.gd`
- `tests/game/test_ending_cutscene.gd`
- `tests/game/test_gamble_table.gd`
- `tests/game/test_hd2d_battle_click.gd`
- `tests/game/test_hd2d_battle_fx.gd`
- `tests/game/test_hd2d_battle_v5.gd`
- `tests/game/test_hd2d_character_presentation.gd`
- `tests/game/test_hd2d_character_walk.gd`
- `tests/game/test_hd2d_city_africa_sea.gd`
- `tests/game/test_hd2d_city_airwalls.gd`
- `tests/game/test_hd2d_city_americas.gd`
- `tests/game/test_hd2d_city_background.gd`
- `tests/game/test_hd2d_city_camera_zoom.gd`
- `tests/game/test_hd2d_city_castle.gd`
- `tests/game/test_hd2d_city_china_jiangnan.gd`
- `tests/game/test_hd2d_city_click.gd`
- `tests/game/test_hd2d_city_cluster_models.gd`
- `tests/game/test_hd2d_city_coast_smooth.gd`
- `tests/game/test_hd2d_city_continuous.gd`
- `tests/game/test_hd2d_city_door_sight.gd`
- `tests/game/test_hd2d_city_fade_ramp.gd`
- `tests/game/test_hd2d_city_flank_space.gd`
- `tests/game/test_hd2d_city_flat.gd`
- `tests/game/test_hd2d_city_flora_spread.gd`
- `tests/game/test_hd2d_city_gate_frames.gd`
- `tests/game/test_hd2d_city_ghost.gd`
- `tests/game/test_hd2d_city_grazing.gd`
- `tests/game/test_hd2d_city_ground_apron.gd`
- `tests/game/test_hd2d_city_harbor.gd`
- `tests/game/test_hd2d_city_house_even_fit.gd`
- `tests/game/test_hd2d_city_house_height.gd`
- `tests/game/test_hd2d_city_house_model_cache.gd`
- `tests/game/test_hd2d_city_house_models.gd`
- `tests/game/test_hd2d_city_house_style.gd`
- `tests/game/test_hd2d_city_houses.gd`
- `tests/game/test_hd2d_city_islamic_r2.gd`
- `tests/game/test_hd2d_city_japan_machiya.gd`
- `tests/game/test_hd2d_city_leftover_europe.gd`
- `tests/game/test_hd2d_city_leftover_piers.gd`
- `tests/game/test_hd2d_city_menu_yield.gd`
- `tests/game/test_hd2d_city_occluders.gd`
- `tests/game/test_hd2d_city_ottoman.gd`
- `tests/game/test_hd2d_city_ottoman_ground.gd`
- `tests/game/test_hd2d_city_palace_b1.gd`
- `tests/game/test_hd2d_city_palace_b2.gd`
- `tests/game/test_hd2d_city_paving.gd`
- `tests/game/test_hd2d_city_port_audit.gd`
- `tests/game/test_hd2d_city_prop_model_parts.gd`
- `tests/game/test_hd2d_city_prop_models.gd`
- `tests/game/test_hd2d_city_rc111.gd`
- `tests/game/test_hd2d_city_rc132_held_key.gd`
- `tests/game/test_hd2d_city_region_art_quiet.gd`
- `tests/game/test_hd2d_city_roads.gd`
- `tests/game/test_hd2d_city_side_windows.gd`
- `tests/game/test_hd2d_city_sign_model_house.gd`
- `tests/game/test_hd2d_city_sign_on_wall.gd`
- `tests/game/test_hd2d_city_static_caches.gd`
- `tests/game/test_hd2d_city_supply_lot.gd`
- `tests/game/test_hd2d_city_supply_ports.gd`
- `tests/game/test_hd2d_city_trees.gd`
- `tests/game/test_hd2d_city_walker.gd`
- `tests/game/test_hd2d_city_walkers.gd`
- `tests/game/test_hd2d_city_wayfinding.gd`
- `tests/game/test_hd2d_duel_backdrop.gd`
- `tests/game/test_hd2d_duel_cast.gd`
- `tests/game/test_hd2d_hero_map_outline.gd`
- `tests/game/test_hd2d_indexed_sprite.gd`
- `tests/game/test_hd2d_local_light.gd`
- `tests/game/test_hd2d_overlay_cover.gd`
- `tests/game/test_hd2d_sea_camera.gd`
- `tests/game/test_hd2d_sea_click.gd`
- `tests/game/test_hd2d_sea_continuous.gd`
- `tests/game/test_hd2d_sea_cover_rc078.gd`
- `tests/game/test_hd2d_sea_demo_port.gd`
- `tests/game/test_hd2d_sea_fleet_tween.gd`
- `tests/game/test_hd2d_sea_idle_and_pick.gd`
- `tests/game/test_hd2d_sea_india_ground.gd`
- `tests/game/test_hd2d_sea_npc_berth.gd`
- `tests/game/test_hd2d_sea_port_labels.gd`
- `tests/game/test_hd2d_sea_rc098_diagonal.gd`
- `tests/game/test_hd2d_sea_rc109_berth.gd`
- `tests/game/test_hd2d_sea_rc118_scout_pick.gd`
- `tests/game/test_hd2d_sea_rc145_seam.gd`
- `tests/game/test_hd2d_sea_rc146_repeat.gd`
- `tests/game/test_hd2d_sea_rc161_fog.gd`
- `tests/game/test_hd2d_sea_rc328_world_tour.gd`
- `tests/game/test_hd2d_sea_responsive.gd`
- `tests/game/test_hd2d_sea_ship_free.gd`
- `tests/game/test_hd2d_sea_ships.gd`
- `tests/game/test_hd2d_sea_step_release.gd`
- `tests/game/test_hd2d_sea_thread_load.gd`
- `tests/game/test_hd2d_sea_wayfinding.gd`
- `tests/game/test_hd2d_v1.gd`
- `tests/game/test_hd2d_v1_city.gd`
- `tests/game/test_hd2d_v2_side_framing.gd`
- `tests/game/test_hd2d_v3_sea.gd`
- `tests/game/test_hd2d_views.gd`
- `tests/game/test_hd2d_walk_feel.gd`
- `tests/game/test_hd2d_walk_redo.gd`
- `tests/game/test_hd2d_walk_run_switch.gd`
- `tests/game/test_hd2d_walk_switches.gd`
- `tests/game/test_hd_fonts.gd`
- `tests/game/test_hd_sea_hud.gd`
- `tests/game/test_info_text_rows.gd`
- `tests/game/test_input_view_lifetime.gd`
- `tests/game/test_m4b_queries.gd`
- `tests/game/test_m4c_combat_queries.gd`
- `tests/game/test_main.gd`
- `tests/game/test_move_body.gd`
- `tests/game/test_ocean_fx.gd`
- `tests/game/test_portrait_entity_lookup.gd`
- `tests/game/test_portrait_ids.gd`
- `tests/game/test_r6_engineering.gd`
- `tests/game/test_rc077_battle_exit_layout.gd`
- `tests/game/test_rc363_enemy_card_after_sink.gd`
- `tests/game/test_rc370_declared_frames.gd`
- `tests/game/test_rc459_grazing_threads.gd`
- `tests/game/test_rc466_city_cache_threads.gd`
- `tests/game/test_rc485_worker_thread_safety.gd`
- `tests/game/test_scene_crossfade.gd`
- `tests/game/test_sea_readings.gd`
- `tests/game/test_story_director.gd`
- `tests/game/test_story_format2.gd`
- `tests/game/test_story_gallery.gd`
- `tests/game/test_story_hero_alias.gd`
- `tests/game/test_story_tier_c.gd`
- `tests/game/test_ui_skin_scaled_cache.gd`
- `tests/game/test_ui_walk_app.gd`
- `tests/game/test_ui_walk_facilities.gd`
- `tests/unit/test_m4b_read_queries.gd`
- `tools/tests/test_hd2d_halve_city_sprites.py`
- `tools/tests/test_hd2d_tileset_tools.py`
- `tools/tests/test_story_gallery_content.py`
- `tools/tests/test_story_presentation.py`
- `tools/tests/test_story_tier_c.py`

## ACC-X-AUDIO-GATE

- `tests/game/test_music_protocol.gd`
- `tests/game/test_scene_music_fallback.gd`
- `tests/game/test_ui_sfx.gd`
- `tools/tests/test_ui_sfx.py`

## ACC-X-CONTENT

- `tests/data/test_content_packs.gd`
- `tests/data/test_game_data.gd`
- `tests/data/test_information_text_content.gd`
- `tests/data/test_world_text_content.gd`
- `tests/flows/economy/test_taoist_temple.gd`
- `tests/flows/fleet/test_r7_discovery_presentation.gd`
- `tests/game/test_art_resolver.gd`
- `tests/game/test_m4c_text.gd`
- `tests/game/test_text_unit_join.gd`
- `tests/game/test_ui_text_bindings.gd`
- `tests/unit/test_fleet_nav_level_up_text.gd`
- `tests/unit/test_hant_hero_names.gd`
- `tests/unit/test_pub_text_bindings.gd`
- `tests/unit/test_rc084_bank_wording.gd`
- `tests/unit/test_ui_review_text.gd`
- `tools/tests/test_build_content.py`
- `tools/tests/test_image_output.py`
- `tools/tests/test_images.py`
- `tools/tests/test_ls11.py`
- `tools/tests/test_manifest.py`
- `tools/tests/test_pack_policy.py`
- `tools/tests/test_packs.py`
- `tools/tests/test_palette_audit.py`
- `tools/tests/test_story_speakers.py`
- `tools/tests/test_text_content.py`
- `tools/tests/test_text_supplement.py`
- `tools/tests/test_ui_review.py`

## ACC-X-DEVICE

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-X-DEVICE-C01 | 1080p（1920×1080）窗口与全屏下各舞台帧时间达 60 FPS，画面完整 | 5 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C02 | 1440p（2560×1440）窗口与全屏下各舞台帧时间达 60 FPS，界面按比例缩放 | 5 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C03 | 系统缩放（Windows 125%/150%，macOS Retina 与外接普通屏）下界面清晰、不错位、不越出安全区 | 6 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C04 | 实体键盘按住方向键的系统连发、焦点导航与输入法关闭时的快捷键 | 5 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C05 | 只用实体手柄从开局到结局（见 docs/release/gamepad-acceptance.md） | 1 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C06 | 切换到其他应用再切回（Alt+Tab / Cmd+Tab、最小化恢复）后输入不卡、音乐继续、无重复按键 | 5 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C07 | 系统休眠后唤醒、合盖再开，游戏继续可玩，计时不跳变，存档不损坏 | 5,7 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C08 | 音量与静音设置生效；切换系统音频输出设备（耳机/扬声器）后声音跟随 | 1 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C09 | 正常退出（关窗口、Cmd+Q、Alt+F4、游戏内结束）不残留进程、不弹错误，偏好已保存 | 1,7 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C10 | 连续游玩两小时：帧时间、静态内存、显存无持续增长，无崩溃 | 5 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C11 | 存档后完全退出，再启动读档，状态与存档时一致 | 7 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |
| ACC-X-DEVICE-C12 | 未签名发布包在全新系统上按 how-to-open.txt 首次打开成功（Gatekeeper / SmartScreen） | 1 | pending | — | 需要实机记录：macOS 待按 docs/release/device-matrix.md 实测；Windows 实机验收按用户 2026-10-22 决定暂缓（M7-1） |

## ACC-X-F4-ZH

- `tests/flows/app/test_ending_flow.gd`
- `tests/game/test_ending_view.gd`
- `tools/tests/test_ending.py`

## ACC-X-NAME-ZH

- `tests/game/test_mobile_platform.gd`
- `tests/game/test_name_entry.gd`
- `tests/game/test_original_name_export.gd`
- `tests/game/test_original_name_tables.gd`
- `tests/unit/test_name_parts.gd`

## ACC-X-NATURAL-ROUTES

- `tests/flows/test_route_sea_distance.gd`
- `tests/flows/test_sea_attack.gd`

## ACC-X-PORTABLE

- `tests/game/test_mobile_platform.gd`
- `tests/game/test_window_preferences.gd`
- `tools/tests/test_manifest_markers.py`

## ACC-X-RNG-BOUND

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-X-RNG-BOUND-C01 | 物品选择器与MENU33动作菜单等待的R100域、次序与次数 | 1,2,4 | covered | tests/flows/app/test_panel_wait.gd::test_panels_are_unproved_wait_but_selectors_keep_menu_draws<br>tests/flows/app/test_ui_wait_consumption.gd::test_wait_draws_change_following_rule_draw_even_when_choice_is_cancelled<br>tests/flows/world/test_item_use_flow.gd::test_wait_draws_come_only_from_picker_and_action_menu |  |
| ACC-X-RNG-BOUND-C02 | 取消与拒绝选择仍保留已发生choose等待消费 | 1,3,4 | covered | tests/flows/app/test_interaction.gd::test_two_menus_number_and_cancel<br>tests/flows/app/test_new_game_flow.gd::test_name_refusal_restores_only_names_and_keeps_wait_draws<br>tests/flows/app/test_ui_wait_consumption.gd::test_wait_draws_change_following_rule_draw_even_when_choice_is_cancelled |  |
| ACC-X-RNG-BOUND-C03 | 未核信息panel不消费且发ui.wait_unverified，不混宿主计时；已核面板按原版那一窗的等待分类 | 4,5 | covered | tests/flows/app/test_panel_wait.gd::test_panels_are_unproved_wait_but_selectors_keep_menu_draws |  |
| ACC-X-RNG-BOUND-C04 | 香油只由apply_cure抽一次R6+10，清槽前后顺序不变 | 1,2,3,4 | covered | tests/flows/world/test_item_use_flow.gd::test_balm_draws_once_with_or_without_storm<br>tests/flows/world/test_item_use_flow.gd::test_load_during_cure_feedback_preserves_committed_effect_but_stops_deletion |  |
| ACC-X-RNG-BOUND-C05 | 等待中会话替换不向新域消费或提交旧状态 | 3,4,7 | covered | tests/flows/app/test_interaction.gd::test_new_context_uses_new_random_source<br>tests/flows/story/test_event_runner.gd::test_menu_service_replacement_stops_answer_write_before_runner_exit<br>tests/flows/world/test_item_use_boundaries.gd::test_replacing_economy_writer_during_feedback_stops_deletion |  |
| ACC-X-RNG-BOUND-C06 | 复用DOS中文版绑定与标签；不把未核英文消费推定为中文 | 6 | covered | tests/unit/foundation/test_game_rng.gd::test_zero_one_and_u16_bounds<br>tests/unit/test_facility_data.gd::test_stock_single_local_candidate_still_advances_three_dos_draws_and_cache_does_not |  |
| ACC-X-RNG-BOUND-C07 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-X-RNG-BOUND-C08 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-X-RNG-BOUND-C09 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-X-RNG-BOUND-C10 | 香油无异常/暴风两分支均仅一次R6、标签world.balm.days，结果15天并删首槽 | 1,2,3,4 | covered | tests/flows/world/test_item_use_flow.gd::test_balm_draws_once_with_or_without_storm |  |
| ACC-X-RNG-BOUND-C11 | 选择2+MENU33选3+取消1共六次R100；反馈wait7不多消费 | 1,4 | covered | tests/flows/world/test_item_use_flow.gd::test_wait_draws_come_only_from_picker_and_action_menu |  |
| ACC-X-RNG-BOUND-C12 | 未核panel等待9与只读表等待8零消费，选择表2和物品取消3累计五次主域调用；已核面板：停在列表/菜单轮询的每单位一次R100，自带47AB或只等键的零消费 | 1,4 | covered | tests/flows/app/test_panel_wait.gd::test_panels_are_unproved_wait_but_selectors_keep_menu_draws<br>tests/flows/app/test_panel_wait.gd::test_verified_panels_follow_original_wait_routine |  |
| ACC-X-RNG-BOUND-C13 | 是/否、姓名、海上选格、海战命令/移动/转向/选格与单挑攻防按等待单位消费主域R100；数字、消息、海上、剧情C7与城市等待静默不消费 | 1,4,5 | covered | tests/flows/app/test_ui_wait_consumption.gd::test_battle_duel_and_battle_picks_draw_one_r100_per_wait_unit<br>tests/flows/app/test_ui_wait_consumption.gd::test_confirm_name_and_sea_map_selects_draw_one_r100_per_wait_unit<br>tests/flows/app/test_ui_wait_consumption.gd::test_verified_free_waits_stay_silent |  |
| ACC-X-RNG-BOUND-C14 | 负等待单位拒绝并诊断不消费；0单位不消费；取消前1单位仍消费 | 1,2,4 | covered | tests/flows/app/test_ui_wait_consumption.gd::test_negative_wait_is_rejected_without_draws_and_zero_wait_draws_nothing |  |
| ACC-X-RNG-BOUND-C15 | 确认框Esc按否，三种应答都按等待单位每单位消费一次主域R100 | 1,4 | covered | tests/flows/app/test_interaction.gd::test_confirm_escape_is_no_and_confirm_consumes_r100_per_wait_unit |  |
| ACC-X-RNG-BOUND-C16 | 两菜单+数字输入+取消累计：仅菜单单位消费，共6次R100 | 1,4 | covered | tests/flows/app/test_interaction.gd::test_two_menus_number_and_cancel |  |
| ACC-X-RNG-BOUND-C17 | 同seed下bound=0/1/一般界限的输出、域后继与调用数 | 2,4 | covered | tests/unit/foundation/test_game_rng.gd::test_zero_one_and_u16_bounds<br>tests/unit/foundation/test_rng_contract.gd::test_research_sequences_for_both_lcg_families |  |
| ACC-X-RNG-BOUND-C18 | 场景（剧情）随机域：EB上界0写0不推进，上界1推进，不碰一般域 | 1,2,4 | covered | tests/unit/foundation/test_rng_contract.gd::test_story_eb_uses_story_domain_zero_writes_zero_without_advance |  |
| ACC-X-RNG-BOUND-C19 | 宿主18.2Hz时钟与原版外层轮询次数的换算 | 5 | blocked | — | 原版外层轮询与宿主计时的换算需动态确认，本批按#28一比一使用等待单位；研究未给出换算合同。 |
| ACC-X-RNG-BOUND-C20 | 等待消费后的种子随存档恢复，读档后的后续调用与不读档一致 | 7 | covered | tests/unit/foundation/test_rng_contract.gd::test_saved_seeds_continue_identically_after_load |  |
| ACC-X-RNG-BOUND-C21 | idle_draws(n)与n次roll(100)等价，带ui.menu.idle标签 | 4 | covered | tests/unit/foundation/test_game_rng.gd::test_wait_and_trace_switch |  |
| ACC-X-RNG-BOUND-C22 | 海战情报INFO51选择等待的R100域、次序与次数：根菜单2单位加取消前1单位共3次主域R100，舰队面板等待不消费 | 1,4 | covered | tests/flows/app/test_ui_wait_consumption.gd::test_battle_information_menu51_waits_draw_main_r100_and_panel_does_not |  |

## ACC-X-SAVE-RECOVER

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-X-SAVE-RECOVER-C01 | 自动槽坏JSON/未来版本/缺内容包三分类及菜单禁用/轮换一致 | 1,3,4,5,6 | covered | tests/flows/fleet/test_inventory_slot_health.gd::test_version_four_save_fills_table_from_pack_initial_state<br>tests/unit/test_m5b_auto_boundaries.gd::test_auto_invalid_reason_matrix_memory_and_real_files<br>tests/unit/test_voyage_log.gd::test_save_round_trip_keeps_entries_and_omits_empty_log<br>tests/unit/test_voyage_log.gd::test_version_three_save_migrates_to_empty_log_idempotently |  |
| ACC-X-SAVE-RECOVER-C02 | 无效旧auto保留原件及备份且列表不显示 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_invalid_legacy_reason_matrix_keeps_source_and_backup |  |
| ACC-X-SAVE-RECOVER-C03 | auto1存在时无论有效性均保留旧auto/备份/目标字节 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_existing_auto_one_keeps_all_legacy_bytes |  |
| ACC-X-SAVE-RECOVER-C04 | 迁移写入/读回/删auto失败保留原件与备份 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_migration_fault_stages_preserve_both_original_files |  |
| ACC-X-SAVE-RECOVER-C05 | 自动槽时间并列按槽顺序，手动槽时间/内容不参与轮换 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_time_ties_slot_order_and_manual_bytes_are_unchanged |  |
| ACC-X-SAVE-RECOVER-C06 | 本自动槽子族之外的手动恢复与其他异常生命周期 | 1,2,3,4,5,6,7 | covered | tests/flows/app/test_m5d_manual_recovery.gd::test_failed_write_keeps_old_manual_slot_and_valid_write_recovers_corrupt_one<br>tests/flows/app/test_m5d_manual_recovery.gd::test_manual_slot_never_recovers_from_backup_file<br>tests/flows/app/test_m5d_manual_recovery.gd::test_manual_slots_classify_corrupt_empty_and_future_without_hiding_valid_ones |  |
| ACC-X-SAVE-RECOVER-C07 | 成功迁移保留孤立auto.bak，列表隐藏且不从孤立bak恢复 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_orphan_backup_remains_invisible_and_never_restores_auto |  |
| ACC-X-SAVE-RECOVER-C08 | 删除auto失败后重启仅重试删除，不再次写已校验auto1 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_delete_retry_is_idempotent_and_does_not_rewrite_auto_one |  |
| ACC-X-SAVE-RECOVER-C09 | 相同无效auto/auto1不能证明已迁移，原件继续保留 | 1,3,4,5,6 | covered | tests/unit/test_m5b_auto_boundaries.gd::test_equal_but_invalid_target_does_not_authorize_source_delete |  |
| ACC-X-SAVE-RECOVER-C10 | 真实存储上的断电中断与原子替换恢复 | 1,2,3,4,5,6,7 | blocked | — | 写入中途断电或进程被杀后的文件状态只能在桌面与移动真机的文件系统上实测，内存后端无法模拟，见真机清单。 |
| ACC-X-SAVE-RECOVER-C11 | 港内存读档列表停着时关窗：写城内保护档并展开等待链退出 | 1,3,6 | covered | tests/game/test_shutdown.gd::test_city_save_list_close_writes_city_protection_and_unwinds |  |

## ACC-X-STAGED-CANCEL

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-X-STAGED-CANCEL-C01 | 选物品取消退出，窗口/MENU33取消回物品选择 | 1,3 | covered | tests/flows/world/test_item_use_flow.gd::test_selector_and_action_cancel_preserve_state |  |
| ACC-X-STAGED-CANCEL-C02 | 佩戴提交后再取消不回退先前装备；三组槽互斥 | 1,2,3 | covered | tests/flows/world/test_item_use_matrix.gd::test_three_groups_are_exclusive_and_later_cancel_keeps_committed_equipment |  |
| ACC-X-STAGED-CANCEL-C03 | 香油失败仍删除第一个同ID槽，后续取消不返还 | 1,2,3 | covered | tests/flows/world/test_item_use_matrix.gd::test_failed_emergency_items_still_delete_first_slot_and_cancel_does_not_refund |  |
| ACC-X-STAGED-CANCEL-C04 | 情报窗口取消不改战斗标记/行动/时间，保留菜单等待随机 | 1,3,4,5 | covered | tests/flows/combat/test_information_flow.gd::test_parent_command_loop_information_cancel_keeps_marks_turn_time_and_menu_waits |  |
| ACC-X-STAGED-CANCEL-C05 | 等待中会话重绑立即中止，不对新会话写入 | 3,7 | covered | tests/flows/combat/test_information_flow.gd::test_rebind_during_information_wait_stops_without_writing_new_session |  |
| ACC-X-STAGED-CANCEL-C06 | 文案等待与嵌套参数不改变既定提交点 | 1,6 | covered | tests/flows/world/test_item_use_matrix.gd::test_cure_commits_before_text_wait_and_deletion_after_it |  |
| ACC-X-STAGED-CANCEL-C07 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-X-STAGED-CANCEL-C08 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-X-STAGED-CANCEL-C09 | 历史空号保留（尚无独立验收语义） | 1 | not_applicable | — | 既有分段编号中的保留空号，未分配独立测试语义；只注册编号，不代表任何业务规则不适用。 |
| ACC-X-STAGED-CANCEL-C10 | MENU33取消回选择器，选择器取消退出；同次只读详情不新增等待 | 1,3 | covered | tests/flows/world/test_item_use_flow.gd::test_selector_and_action_cancel_preserve_state |  |
| ACC-X-STAGED-CANCEL-C11 | MENU33等待中替换会话返回LOAD_REQUESTED，旧物品未装备 | 1,3 | covered | tests/flows/world/test_item_use_flow.gd::test_load_during_action_menu_exits_before_writes |  |
| ACC-X-STAGED-CANCEL-C12 | 香油反馈等待读档：旧效果已提交，旧槽仍在，R6一次，停止删除 | 1,3,4 | covered | tests/flows/world/test_item_use_flow.gd::test_load_during_cure_feedback_preserves_committed_effect_but_stops_deletion |  |
| ACC-X-STAGED-CANCEL-C13 | 装备反馈等待读档：LOAD_REQUESTED且旧物品仍未装备 | 1,3 | covered | tests/flows/world/test_item_use_flow.gd::test_load_during_equip_feedback_stops_equipment_write |  |
| ACC-X-STAGED-CANCEL-C14 | 反馈已清坏血但经济writer替换时，旧/新槽均不删除并返回LOAD_REQUESTED | 1,3 | covered | tests/flows/world/test_item_use_boundaries.gd::test_replacing_economy_writer_during_feedback_stops_deletion |  |
| ACC-X-STAGED-CANCEL-C15 | 装备反馈时人物writer替换，旧/新装备均不写并返回LOAD_REQUESTED | 1,3 | covered | tests/flows/world/test_item_use_boundaries.gd::test_replacing_fleet_writer_during_feedback_stops_equipment_write |  |
| ACC-X-STAGED-CANCEL-C16 | 船价议价取消：恢复原报价后仍查资金并付款、命名，已付不回滚 | 1,3 | covered | tests/flows/test_shipyard_flow.gd::test_price_number_cancel_returns_silently<br>tests/flows/test_shipyard_purchase.gd::test_used_price_input_cancel_returns_without_paying |  |
| ACC-X-STAGED-CANCEL-C17 | 市场议价/数量取消回列表不付款；同次访问已提交的买入保留 | 1,3 | covered | tests/flows/economy/test_market.gd::test_all_buy_cancel_points_preserve_money_cargo_rates<br>tests/flows/economy/test_market.gd::test_buy_sell_normal_and_committed_purchase_survives_cancel |  |
| ACC-X-STAGED-CANCEL-C18 | 命名取消：新造付款后有预填名的命名页取消即沿用默认名放行（DEC-SHIP-NAME-DEFAULT，产品差异），王室赠船赠予后命名框预填船型名、取消即沿用默认名放行（RC-353），均不二次收费；改造→更改船名取消仍为取消改名、保留前名 | 1,3 | covered | tests/flows/test_facility_boundaries.gd::test_gift_name_back_or_empty_submit_keeps_type_name<br>tests/flows/test_facility_boundaries.gd::test_gift_name_rename_after_default_prompt_without_second_gift_or_payment<br>tests/flows/test_fleet.gd::test_name_flow_cancel_validation_and_equipment_keep_previous_commit<br>tests/flows/test_shipyard_purchase.gd::test_order_name_back_keeps_type_name_and_capacity_cancel_keeps_paid_pending |  |
| ACC-X-STAGED-CANCEL-C19 | 改舱取消：超载不扣费不部分写；炮数取消回船员；改造逐项提交跨菜单退出保留 | 1,3 | covered | tests/flows/test_shipyard_flow.gd::test_capacity_gun_cancel_goes_back_to_crew_then_preserves_existing_state<br>tests/flows/test_shipyard_flow.gd::test_capacity_overload_rejects_without_fee_or_partial_capacity_write<br>tests/flows/test_shipyard_flow.gd::test_remodel_figurehead_guns_and_name_commit_across_menu_exit |  |
| ACC-X-STAGED-CANCEL-C20 | 比例箭头：每次箭头即提交，取消退出保留；人数取消保留前次健康，剩余池须确认解散 | 1,3 | covered | tests/flows/test_fleet_condition.gd::test_arrow_cancel_keeps_prior_change<br>tests/flows/test_fleet_condition.gd::test_number_cancel_keeps_previous_health_and_remaining_pool_requires_confirmation |  |
| ACC-X-STAGED-CANCEL-C21 | 俘获后取消：俘获先提交再命名重试；确认取消不改实体；俘获取消不撤销先前货池随机 | 1,3,4 | covered | tests/unit/combat/test_capture_flow.gd::test_cancel_confirmation_leaves_all_entities_unchanged<br>tests/unit/combat/test_capture_flow.gd::test_capture_commits_before_name_retries_and_preserves_source<br>tests/unit/combat/test_loot_flow.gd::test_capture_cancel_does_not_undo_earlier_pool_random |  |
| ACC-X-STAGED-CANCEL-C22 | 港口改名取消恢复旧名并退出父设施，成功名存档往返 | 1,3,7 | covered | tests/flows/test_harbor.gd::test_rename_old_save_missing_custom_and_duplicate_cancel_success |  |
| ACC-X-STAGED-CANCEL-C23 | 炮装备先付款后取消，保留已付炮型与数量 | 1,3 | covered | tests/flows/test_fleet.gd::test_equipment_flow_price_then_cancel_preserves_paid_cannons |  |
| ACC-X-STAGED-CANCEL-C24 | 付费服务的后续取消不退款：占卜伙伴列表、国家情报显示 | 1,3 | covered | tests/flows/test_facility_commands.gd::test_fortune_paid_mates_cancel_keeps_fee<br>tests/flows/test_facility_commands.gd::test_guild_info_cancel_after_payment_does_not_refund_or_recompute |  |
| ACC-X-STAGED-CANCEL-C25 | 酒馆分阶段：请客取消后付款保留气氛；招募全额退款仍设当日位 | 1,3 | covered | tests/flows/test_pub_flow.gd::test_recruit_full_refund_still_sets_daily_flag_and_does_not_reset_visit_mood<br>tests/flows/test_pub_flow.gd::test_treat_cancel_then_payment_preserves_mood_and_missing_waitress_is_safe |  |
| ACC-X-STAGED-CANCEL-C26 | 分阶段提交后存档：已付待交船与已佩戴装备读档后保留并可继续 | 3,7 | covered | tests/flows/test_shipyard_purchase.gd::test_pending_order_survives_save_then_delivers_from_loaded_state<br>tests/flows/world/test_item_use_matrix.gd::test_equipment_and_deletion_survive_save_and_flow_continues_on_loaded_state |  |
| ACC-X-STAGED-CANCEL-C27 | 宿主计时器维度 | 5 | not_applicable | — | 设施/经济业务不读取宿主计时器；宿主计时只在K13呈现层（ACC-M13-INPUT/ACC-X-DEVICE）。模拟时间维度由同族其他用例核验。 |
| ACC-X-STAGED-CANCEL-C28 | MENU55取消回父菜单，申请成功后仍回MENU55 | 1,3,4 | covered | tests/flows/economy/test_palace_grants.gd::test_privateer_success_last_slot_messages_and_loop |  |
| ACC-X-STAGED-CANCEL-C29 | 免税第一/第二确认取消均不扣款、不授予 | 1,3,4 | covered | tests/flows/economy/test_palace_grants.gd::test_tax_confirm_cancels_and_insufficient_cash |  |

## ACC-X-STORY-STATIC

- `tests/flows/story/test_battle_hooks.gd`
- `tests/flows/story/test_event_runner.gd`
- `tests/flows/story/test_modern_insert_seville.gd`
- `tests/flows/story/test_modern_inserts.gd`
- `tests/flows/story/test_real_entries.gd`
- `tests/flows/story/test_sea_day_hook.gd`
- `tests/flows/story/test_story_native.gd`
- `tests/flows/story/test_story_service.gd`
- `tests/flows/story/test_story_tasks.gd`
- `tests/unit/story/test_story_dispatch.gd`
- `tests/unit/story/test_story_vars.gd`
- `tools/tests/test_story_reachability.py`

## ACC-X-TIME-SEAM

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-X-TIME-SEAM-C01 | 出港：城市成本先消费，海上第一步再+1，追赶时隙按序 | 1,3,5 | covered | tests/flows/test_city_flow.gd::test_harbor_is_building_preserves_return_position_and_hook_once<br>tests/flows/test_voyage.gd::test_departure_preserves_position_and_city_cost_then_stopped_step_costs_one |  |
| ACC-X-TIME-SEAM-C02 | 设施父层出航先消费入口成本；拒绝出航保留成本与城市会话 | 1,3,4 | covered | tests/flows/test_building_visit.gd::test_harbor_sail_consumes_entry_cost_before_leaving_and_decline_keeps_it |  |
| ACC-X-TIME-SEAM-C03 | 靠港（显式/菜单）：NPC→靠港→INC/追赶→world→ARRIVED，只一个tick | 1,3,5 | covered | tests/flows/test_voyage.gd::test_explicit_port_accept_finishes_time_and_world_before_arrived<br>tests/flows/test_voyage.gd::test_menu_port_call_finishes_single_tick |  |
| ACC-X-TIME-SEAM-C04 | 靠港拒绝：恢复无港并退出，但当前父步仍+1 | 1,3 | covered | tests/flows/test_voyage.gd::test_reject_port_restores_no_port_and_unknown_marker_cannot_bypass_visibility |  |
| ACC-X-TIME-SEAM-C05 | 完整回合：战斗内部tick与父层INC分别计数 | 1,5 | covered | tests/flows/test_sea_time.gd::test_forty_completed_sequences_and_parent_tick_are_separate |  |
| ACC-X-TIME-SEAM-C06 | 夜幕入口：≥63不多打一轮；62完成一轮后夜幕并跳过父层INC | 1,2,5 | covered | tests/flows/test_sea_time.gd::test_night_entry_and_incomplete_round_do_not_add_battle_time<br>tests/flows/test_voyage.gd::test_tick_62_encounter_completes_one_round_before_night_and_skips_parent_inc |  |
| ACC-X-TIME-SEAM-C07 | F0加载：输入期、world回调、日结回调采用新状态时旧栈不写、不追赶 | 1,3,5,7 | covered | tests/flows/test_sea_time.gd::test_callback_adopting_loaded_state_aborts_old_stack_without_advancing_new_state<br>tests/flows/test_voyage.gd::test_loading_during_input_exits_before_old_movement_and_parent_tick<br>tests/flows/test_voyage.gd::test_world_callback_adoption_returns_load_and_closes_old_calendar |  |
| ACC-X-TIME-SEAM-C08 | G终止：追赶在G检查前，跳过玩家移动与父层INC | 1,3,5 | covered | tests/flows/test_sea_time.gd::test_termination_catches_up_before_gate_but_load_does_not<br>tests/flows/test_voyage.gd::test_nonzero_g_skips_player_movement_and_parent_tick |  |
| ACC-X-TIME-SEAM-C09 | NPC阶段终止阻止靠港提示与港号写入 | 1,3 | covered | tests/flows/test_voyage.gd::test_npc_terminal_prevents_port_prompt_and_port_write |  |
| ACC-X-TIME-SEAM-C10 | 登陆Wait一个tick后LANDED；重开跳过入场确认 | 1,5 | covered | tests/flows/test_sea_menu.gd::test_landing_wait_returns_landed_after_one_tick_and_reopen_skips_entry_confirm |  |
| ACC-X-TIME-SEAM-C11 | 海上菜单读档：跳过本步tick | 1,5,7 | covered | tests/flows/test_sea_menu.gd::test_items_cancel_reopens_menu_then_options_load_skips_tick |  |
| ACC-X-TIME-SEAM-C12 | 时间接缝零随机；登陆选点取消不取业务随机 | 4 | covered | tests/flows/test_sea_menu.gd::test_landing_picker_cancel_does_not_write_or_take_business_random<br>tests/flows/test_sea_time.gd::test_forty_completed_sequences_and_parent_tick_are_separate |  |
| ACC-X-TIME-SEAM-C13 | 宿主墙钟延迟不改变内部tick、父层步进与战略追赶 | 5 | covered | tests/flows/test_sea_time.gd::test_host_wall_clock_delays_do_not_change_game_ticks_catchup_or_random |  |
| ACC-X-TIME-SEAM-C14 | 读档继续：新上下文只恢复日期，不重放旧追赶/天气 | 5,7 | covered | tests/flows/test_sea_time.gd::test_fresh_loaded_state_restores_date_without_replaying_old_work |  |
| ACC-X-TIME-SEAM-C15 | 靠港与出港确认使用正式界面文案键 | 6 | covered | tests/flows/test_harbor.gd::test_departure_accumulator_boundary_and_confirmed_commit<br>tests/flows/test_voyage.gd::test_explicit_port_accept_finishes_time_and_world_before_arrived |  |
| ACC-X-TIME-SEAM-C16 | 自动航行到达后拒绝重选、取消选点仍执行NPC与一个日历步 | 1,5 | covered | tests/flows/test_voyage.gd::test_auto_arrival_ends_still_runs_npc_and_one_calendar_step |  |
| ACC-X-TIME-SEAM-C17 | 中途出港采用当日海上日入口，不重入A0剧情 | 1,7 | covered | tests/flows/story/test_sea_day_hook.gd::test_noon_departure_skips_but_sea_load_reruns_once |  |
| ACC-X-TIME-SEAM-C18 | 部分战斗正常返回后序位复位，父步之后下一次遭遇从0开始 | 1,3 | covered | tests/flows/test_voyage.gd::test_partial_battle_return_resets_sequence_for_next_encounter_after_parent_step |  |

## ACC-X-WIDTH

| 编号 | 标题 | 维度 | 状态 | 测试 | 原因 |
|---|---|---|---|---|---|
| ACC-X-WIDTH-C01 | u8/u16/u32在0、最大、最大+1、负数处回绕 | 2 | covered | tests/unit/foundation/test_int_ops.gd::test_unsigned_widths |  |
| ACC-X-WIDTH-C02 | s8/s16/s32在符号边界处按二进制补码解释 | 2 | covered | tests/unit/foundation/test_int_ops.gd::test_signed_widths |  |
| ACC-X-WIDTH-C03 | 有符号除法向零，余数符号随被除数，四种符号组合 | 2 | covered | tests/unit/foundation/test_int_ops.gd::test_division_and_remainder_signs |  |
| ACC-X-WIDTH-C04 | 研究写明低16位乘积再除时先截断再除，不能交换 | 2 | covered | tests/unit/combat/test_loot_rules.gd::test_dos_low_product_precedes_supply_division<br>tests/unit/economy/test_trade_rules.gd::test_price_width_and_specialty<br>tests/unit/foundation/test_int_ops.gd::test_clamp_and_operation_order |  |
| ACC-X-WIDTH-C05 | 溢出输入与正常容量输入分开：买入额723×363低字305、补给3000×30低字244 | 1,2,3 | covered | tests/unit/combat/test_loot_rules.gd::test_dos_low_product_precedes_supply_division<br>tests/unit/economy/test_trade_rules.gd::test_buy_low_word_and_sell_requote |  |
| ACC-X-WIDTH-C06 | s16解释负价与负数量：卖价-101→65435，货物65530×2/3→-4 | 2 | covered | tests/unit/combat/test_loot_rules.gd::test_goods_split_discards_remainder_and_uses_signed_quantity<br>tests/unit/economy/test_trade_rules.gd::test_price_width_and_specialty |  |
| ACC-X-WIDTH-C07 | 奇数半价：NPC投资扣floor(半)余ceil(半)，议价阈值中间项向零截断 | 1,2,3 | covered | tests/flows/test_npc_business.gd::test_investment_only_one_account_equal_prefers_industry_and_deducts_even_both_full<br>tests/unit/economy/test_trade_rules.gd::test_price_width_and_specialty |  |
| ACC-X-WIDTH-C08 | 市场半价预检：资金低于价格一半拒绝，边界59/60 | 1,2 | covered | tests/flows/economy/test_market.gd::test_half_price_precheck_and_zero_quantity_bound |  |
| ACC-X-WIDTH-C09 | 任务奖惩：E6有符号WORD乘额度封顶，E7扣款不低于0 | 1,2,3 | covered | tests/flows/story/test_story_native.gd::test_task_money_signed_word_cap_and_e7_floor |  |
| ACC-X-WIDTH-C10 | 面板：汇总有符号乘积与无符号最小值、独立向量与中文炮表 | 2 | covered | tests/unit/test_fleet_summary.gd::test_independent_summary_vectors_and_chinese_gun_tables<br>tests/unit/test_fleet_summary.gd::test_summary_signed_product_and_unsigned_min |  |
| ACC-X-WIDTH-C11 | 战利品：金额u16(百+1)×100、货物分配丢余数、DOS补给MUL后清DX再DIV | 2,6 | covered | tests/unit/combat/test_loot_rules.gd::test_cash_word_increment_and_unsigned_money_wrap<br>tests/unit/combat/test_loot_rules.gd::test_dos_low_product_precedes_supply_division<br>tests/unit/combat/test_loot_rules.gd::test_goods_split_discards_remainder_and_uses_signed_quantity |  |
| ACC-X-WIDTH-C12 | clamp闭区间两端与区间内 | 2 | covered | tests/unit/foundation/test_int_ops.gd::test_clamp_and_operation_order |  |
| ACC-X-WIDTH-C13 | 超过浮点精确范围的整数除法不经过float | 2 | covered | tests/unit/foundation/test_int_ops.gd::test_division_and_remainder_signs |  |
| ACC-X-WIDTH-C14 | 阶段向量：s16乘积越界后除、u16低字后除与先除后截断结果不同、奇数折半 | 2 | covered | tests/unit/foundation/test_int_ops.gd::test_signed_product_low_word_then_divide_stage_vectors |  |
| ACC-X-WIDTH-C15 | 玩家资金u32加减回绕 | 2,3 | covered | tests/flows/economy/test_market.gd::test_money_wrap_and_cargo_partial_load |  |
| ACC-X-WIDTH-C16 | 情報菜单剩余窗口（MENU26第5–9项）的面板数值宽度 | 1,2 | blocked | — | 窗口未实现：诊断 fleet.info_window_unwired（#152 第一节，待M5-A研究落地），无调用点可验证。 |
| ACC-X-WIDTH-C17 | 共享算术与随机、时间 | 4,5 | not_applicable | — | IntOps只做定宽运算，不调用随机、不读时间；各调用点随机次序和时间由各领域族验收。 |
| ACC-X-WIDTH-C18 | 共享算术的存档边界 | 7 | not_applicable | — | 纯算术没有存档/读档边界；字段宽度往返由ACC-M03-STATE-C08/C16覆盖。 |
