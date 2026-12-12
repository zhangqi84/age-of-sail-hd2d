# #160/6230592924：场景选曲表。temporary=true 的行是获批的现代临时选曲，不能重标为DOS自然场景研究；
# #326 线4 起 sea 一行改为 DOS 中文 MAIN.EXE 实证（dos_call），duel 一行按原版“不另选曲”沿用当前曲；
# APP-13 起 battle 一行也按 DOS 实证走原版请求协议，目前没有临时行。
# 证据与待查项见 docs/validation/music-sea-duel.md。
class_name SceneMusicFallback
extends RefCounted

const WINDOWS_SHA256: String = "6c2739bb452178416472a61940ac67f672e7d8e6a1b6f1d8c25d67cafd60beaf"
const DOS_SHA256: String = "5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc"
const ROWS: Dictionary = {
	&"battle":
	{
		"temporary": false,
		"request": 16,
		"dos_resource_row": 13,
		"dos_call": "海战初始化1000:FCF9内1000:FD0A（文件14F0A）MOV AL,10h; CALL 9670，请求16",
		"basis": "APP-13/COMBAT-26：改走原版请求协议，写current/dirty；音乐关后再开会补播。战后由回海上时的851F海上请求接手",
		"unknown": "",
	},
	&"sea":
	{
		"temporary": false,
		"request": -1,
		"request_rule": &"hero_plus_4",
		"hero_requests": [4, 5, 6, 7, 8, 9],
		"dos_call": "海上画面建立/重建1000:851F内1000:8610（文件D810）MOV AL,[12B5]; ADD AL,4; CALL 9670",
		"basis":
		"DS:12B5只在选主角时写入，即主角编号0..5；请求4..9经E870表映射D2行1、2、3、6、5、4。航行途中不换曲。Windows版纬度分支在DOS中文版不存在",
		"unknown": "2fd9:0F37、2fd9:7A72两处调用851F的场景身份未核；内容包新增主角不在4..9内时保持静默",
	},
	&"duel":
	{
		"temporary": false,
		"request": -1,
		"keep_current": true,
		"dos_call": "单挑核心1fea:2AF8（文件17B98）及其下213个函数都不调用9670",
		"basis": "原版单挑不另选曲：海战中的单挑沿用海战曲，剧情单挑沿用当时的曲子",
		"unknown": "调用图不含间接调用；单挑结果码6/7的胜负含义与战后选曲未核",
	},
}


static func row(phase: StringName) -> Dictionary:
	var value: Dictionary = ROWS.get(phase, {})
	return value.duplicate(true)


## 按场景行与当前主角求请求号；-1 表示无可用请求。
static func request_for(phase: StringName, hero_id: int = -1) -> int:
	var value: Dictionary = ROWS.get(phase, {})
	if value.get("request_rule", &"") == &"hero_plus_4":
		var requests: Array = value.get("hero_requests", [])
		return hero_id + 4 if requests.has(hero_id + 4) and hero_id >= 0 else -1
	return value.get("request", -1)
