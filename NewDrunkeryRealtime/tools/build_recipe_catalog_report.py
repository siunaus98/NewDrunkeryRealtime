"""Summarize current runtime-exported recipes without changing the prior audit."""
from pathlib import Path
import json

root = Path(__file__).resolve().parents[1]
work = root / '_artifact_work/recipe_catalog_20261207'
before = json.loads((work / 'before.json').read_text(encoding='utf-8'))
after = json.loads((work / 'after.json').read_text(encoding='utf-8'))
costs = json.loads((work / 'ingredient_costs.json').read_text(encoding='utf-8'))
old = {r['id']: r for r in before}
names = {r['id']: r['name'] for r in before + after + costs}
category = {'drink':'酒水', 'small_plate':'小菜', 'main_dish':'主菜', 'dessert':'甜品'}
level = {1:'初级', 2:'中级', 3:'高级'}
states = {'':'酒水', 'cut':'切', 'roast_rare':'烤·微生', 'roast_medium':'烤·半熟', 'roast_well':'烤·全熟', 'grind_coarse':'磨·粗', 'grind_fine':'磨·细'}
def is_boss(row):
    return any(e['item_id'] in ['sandworm_core','scorpion_claw','vulture_featherheart','monitor_tenderloin'] for e in row['recipe'])
def recipe(row):
    parts=[]
    for e in row['recipe']:
        name=names[e['item_id']]
        if e.get('source')=='barrel':
            parts.append(name+'（酿）')
            continue
        name += '（'+states[e.get('process_state','')]+')'
        if e.get('count',1)>1: name += '×'+str(e['count'])
        if e.get('accepted_process_states'): name+='〔客单变化〕'
        parts.append(name)
    return '＋'.join(parts)
lines=['# 酒水简化与菜品分布调整（2026-12-07）', '', '本轮已调整配方、分类、收益、图鉴与选菜候选；甜品配方常驻提示仅作设计讨论，尚未实装。', '',
'## 规则与数量', '',
'中级酒水：两种材料，恰好一酒水＋一加工食材。高级酒水：三种材料，允许两酒水＋一食材、一酒水＋两食材；当前两酒底款的金币与经验均严格高于一酒底款。其他中级三种、高级四种；五道甜品全部为含酒的高级料理。', '',
'| 类型 | 初级 | 中级 | 高级 | 合计 |', '|---|---:|---:|---:|---:|']
for cat,label in category.items():
    counts=[sum(r['category']==cat and r['level']==lv and not is_boss(r) for r in after) for lv in [1,2,3]]
    lines.append(f'| {label} | {counts[0]} | {counts[1]} | {counts[2]} | {sum(counts)} |')
lines += ['', '普通料理41道，另有4道高级BOSS主菜，共45道。', '',
'## 本轮具体取舍', '',
'- 旱霜菜卷降为初级，改为切白菜＋切脆芽。',
'- 删除重复定位的初级「禽肉脆芽卷」、中级「旱霜包肉」；保留旧常量与美术资源供历史引用，移出配方、图鉴与候选。旧模板客单也已更换。',
'- 新增高级小菜「莳萝酒香盏」：绿洲葡酒＋切砂冠花＋切白菜＋莳萝细粉，提供独立的成品与装盘图标。',
'- 中级小菜含酒两道：梅香芽片、砂冠花烤盅。高级小菜含酒两道：晴梅炙盏、莳萝酒香盏。',
'- 普通主菜初/中/高级含酒数量为1/2/2：麦酒烤禽；绿洲香锅、莳萝禽锅；驼肉双烧、酒香拼盘。',
'- 五道甜品保留，原有三道中级升为高级；全部四种材料且含基础酒水。晴梅甜羹仍可在中区取齐，教学使用其真实新配方生成示例。',
'- 中级「双酿酒」不再含双酒底，显示名改为「绿洲麦酿」；「梅露莳萝酿」改为「绿洲莳萝酿」；「砂金禽饼」改为「麦酒烤禽」，避免名字与新配方矛盾。ID不变。',
'- 莳萝禽锅的烤禽肉固定为半熟，减少中级菜的随机火候负担；含酒本身不计入熟成度随机变化。',
'- 延续上一轮获取、烤/磨/切、前置酿酒与切换负担的统一金币/经验公式，按新配方重算；未改来客频率或敌人数据。', '',
'## 全部配方与收益', '',
'收益为基础金币/经验，未乘骰子、祝福、设施、熟成扣减、BOSS客单倍率与剩余耐心奖励。「客单变化」仍按订单的具体加工阶段执行。', '']
for cat,label in category.items():
    lines += [f'### {label}', '', '| 菜品 | 等级 | 配方 | 金币 | 经验 |', '|---|---|---|---:|---:|']
    for r in after:
        if r['category']!=cat: continue
        lines.append(f'| {r["name"]} | {level[r["level"]]}'+('·BOSS' if is_boss(r) else '')+f' | {recipe(r)} | {r["gold"]} | {r["xp"]} |')
    lines.append('')
lines += ['## 变化对照', '', '| 菜品 | 旧等级→新等级 | 旧配方→新配方 | 金币 | 经验 |', '|---|---|---|---:|---:|']
for r in after:
    b=old.get(r['id'])
    if b is None:
        lines.append(f'| {r["name"]} | 新增高级 | {recipe(r)} | —→{r["gold"]} | —→{r["xp"]} |')
    elif b['recipe']!=r['recipe'] or b['level']!=r['level']:
        lines.append(f'| {r["name"]} | {level[b["level"]]}→{level[r["level"]]} | {recipe(b)} → {recipe(r)} | {b["gold"]}→{r["gold"]} | {b["xp"]}→{r["xp"]} |')
lines += ['', '## 甜品配方显示：讨论方案，尚未制作', '',
'当前玩家可通过组合台打开料理图鉴，也可以从Esc中的图鉴查看甜品。前者需要走到设施，后者会中断当前操作；都不是方便持续参照的方式。', '',
'建议本局菜单有甜品时，出现独立、可收起的甜品配方卡：默认本局唯一甜品，展开显示成品、四种材料图标、加工标记及库存；收起保留甜品图标。它不进入订单队列，不显示耐心条，也不占一个客人位置。未来菜单允许多个甜品时再加收藏切换，当前不增加浏览步骤。具体位置与展开方式待讨论。', '',
'源数据：`_artifact_work/recipe_catalog_20261207/before.json`、`after.json`。验证脚本：`validate_recipe_catalog_revision.gd`（数量/含酒比例/双酒收益）、`validate_recipe_workload_economy.gd`（匹配/随机熟成/真实获取与结算），以及该目录回归日志。', '']
out=root/'Docs/酒水简化与菜品分布调整_2026-12-07.md'
out.write_text('\n'.join(lines),encoding='utf-8')
assert len(after)==45
print('Catalog report generated; 45 recipes')
