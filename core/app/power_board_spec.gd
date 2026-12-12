# 势力状况（用户 2026-11-05 定版式 B）：地域菜单带上各地域的港口数据，界面选地域时就能在同一窗里列出。
class_name PowerBoardSpec
extends TableMenuSpec

## 势力板上本国在该地域没有港。
const NO_PORTS: int = -2

## 我国同盟港总数这句话。
var summary: TextRef
## 表头，原版一条文字，列之间用空格隔开。
var header: TextRef
## 与 options 同序，每个地域一组 [港名, 支持度, 工业, 商业]。
var regions: Array[Array] = []
## A3 一屏势力板：与 options 同序，各地域的贸易收益（PalacePowerRules.income）；航路中断为 BROKEN（-1），
## 本国在该地域没有港为 NO_PORTS（-2）。原版选地域后才念的收益句，界面可直接并进这一屏。
var incomes: Array[int] = []
