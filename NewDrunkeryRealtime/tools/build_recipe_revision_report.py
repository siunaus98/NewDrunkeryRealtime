"""Build a reviewable Markdown audit from the Godot-exported runtime values."""
from collections import Counter
import json
from pathlib import Path
import re

PROJECT = Path(__file__).resolve().parents[1]
WORK = PROJECT / '_artifact_work' / 'recipe_economy_20261207'
before = json.loads((WORK / 'before.json').read_text(encoding='utf-8'))
after = json.loads((WORK / 'after.json').read_text(encoding='utf-8'))
costs = json.loads((WORK / 'ingredient_costs.json').read_text(encoding='utf-8'))
old = {row['id']: row for row in before}
defs = (PROJECT / 'Scripts/Kitchen/TestItemDefs.gd').read_text(encoding='utf-8')
constants = dict(re.findall(r'const (\w+): StringName = &"([^"]+)"', defs))
names = {row['id']: row['name'] for row in after + costs}
category = {'drink': '酒水', 'small_plate': '小菜', 'main_dish': '主菜', 'dessert': '甜品'}
level = {1: '初级', 2: '中级', 3: '高级'}
state = {'': '生', 'cut': '切', 'roast_rare': '烤·微生', 'roast_medium': '烤·半熟', 'roast_well': '烤·全熟', 'grind_coarse': '磨·粗', 'grind_fine': '磨·细'}
boss_ids = {'sandworm_core', 'scorpion_claw', 'vulture_featherheart', 'monitor_tenderloin'}


def recipe_text(row):
    parts = []
    for item in row['recipe']:
        item_id = item['item_id']
        name = names[item_id]
        if item.get('source') == 'barrel':
            parts.append(f'{name}（酿；每份原料出两杯）')
            continue
        method = state[item.get('process_state', '')]
        if item_id.startswith('drink_'):
            method = '酒桶成品'
        label = f'{name}（{method}）'
        if int(item.get('count', 1)) != 1:
            label += f'×{int(item["count"])}'
        if item.get('accepted_process_states'):
            choices = '/'.join(state[s].split('·')[-1] for s in item['accepted_process_states'])
            label += f'〔客单候选：{choices}〕'
        parts.append(label)
    return '＋'.join(parts)


lines = [
    '# 料理配方与基础收益重制（2026-12-07）',
    '',
    '来源：修改前、修改后的 `TestItemDefs.gd` 运行时导出，分别保存在 `_artifact_work/recipe_economy_20261207/before.json` 与 `after.json`。',
    '',
    '## 采用的规则',
    '',
    '- 中级统一为三种、三份组合材料；高级统一为四种、四份，含四道BOSS专属主菜。酒桶产出的基础酒水是一种组合材料；同一原料加工成两种形态不能凑成两种材料。初级配方保留既有教学与定位。',
    '- 46道料理（含三种酒桶基础酒）均重新计算金币与经验，不再给莳萝禽锅或日出甜宴单独指定35%加成。菜品数量、类别和等级不变；未改菜单选择、解锁制度、来客频率、战斗数值。',
    '- 加工操作负担：切1.5、粗磨1.8、细磨2.2、微生烤3.0、半熟烤3.5、全熟烤4.0；烤另加火候注意力1.5，磨另加0.4。数值为平衡权重，不是实际耗时。',
    '- 每杯酒的制作负担3.0。将基础酒水作为另一道料理的材料时，额外增加6金币、2经验；两杯分别计价。单独上基础酒没有该前置依赖加成。',
    '- 一次酿造产两杯，一次研磨产四份，原料获取成本分别按1/2与1/4分摊；取用和跨设施操作仍计入加工负担。因实际消耗原料不同，加工负担排序不意味着任何磨制菜都必须比使用同种原料的切配菜更贵。',
    '- 多工序切换每多一种加工方式增加0.75成本。熟成度精度和客单变化分别计价：客单从多个候选中挑选一个具体要求，不视为“任选其一都正确”。',
    '- 中级每个加工家族的熟成度统一随机，高级每单只随机变化一个材料，其余固定，沿用现有客单规则。难度变化计入收益，不改该规则。',
    '',
    '## 原料获取评估',
    '',
    '采用稳定可规划的基础路线：植物优先使用采集路线；肉类使用其对应敌人的真实地区生命值与平均掉落数。植物的非肉战斗掉落有概率门槛，作为额外补给而不当作稳定来源。采集数量与地区血量来自当前正式流程；接敌、走位、旅程与风险权重为本轮设计估计，后续可用真人试玩校准。',
    '',
    '采集单位成本＝（搜寻时长＋旅程权重）÷平均采集量。战斗单位成本＝（轻击次数×0.18×走位系数＋接敌权重＋旅程权重）÷平均掉落＋风险权重；基础轻击100点。正式BOSS生成将掉落统一覆盖为三份，模型使用三份。',
    '',
    '| 原料 | 稳定路线 | 搜寻秒/敌人血量 | 平均产出 | 单位获取成本 |',
    '|---|---|---:|---:|---:|',
]
for row in costs:
    spec = row['acquisition']
    route = {'forage': '采集', 'battle': '战斗', 'boss': 'BOSS战斗'}[spec['source']]
    measure = f'{spec["action_seconds"]:g}秒' if 'action_seconds' in spec else f'{spec["health"]}HP'
    lines.append(f'| {row["name"]} | {route} | {measure} | {spec["yield"]:g} | {row["cost"]:.2f} |')
lines += [
    '',
    '## 基础收益公式',
    '',
    '金币＝等级基底＋类别基底＋获取成本×2＋加工成本×1.5＋注意力成本×1.5＋切换成本＋熟成变化成本＋酒水前置加成。',
    '',
    '经验＝等级基底＋类别基底＋获取成本×0.65＋加工成本×0.5＋注意力成本×0.5＋切换成本×0.35＋熟成变化成本×0.35＋酒水前置加成。两者各自四舍五入，最低1，不再以金币乘固定比例代替经验评估。',
    '',
    '| 基底 | 初级 | 中级 | 高级 |',
    '|---|---:|---:|---:|',
    '| 金币 | 8 | 22 | 42 |',
    '| 经验 | 3 | 7 | 12 |',
    '',
    '| 类别追加 | 酒水 | 小菜 | 主菜 | 甜品 |',
    '|---|---:|---:|---:|---:|',
    '| 金币 | 0 | 5 | 11 | 17 |',
    '| 经验 | 0 | 1 | 2 | 3 |',
    '',
    '下表均为基础收益，未叠加角色骰子、祝福、事件、设施、熟成度不符扣减或BOSS客人的额外倍率。BOSS客单自身原有倍率与剩余耐心奖励继续在基础收益之外结算。',
    '',
    '## 全部配方与新旧收益',
    '',
    '“客单候选”表示可能被点到的熟成度；最终仍要按订单上的具体熟成度制作以获得完整收益。',
]
for cat in category:
    lines += ['', f'### {category[cat]}', '', '| 菜品 | 等级 | 新配方 | 金币（旧→新） | 经验（旧→新） |', '|---|---|---|---:|---:|']
    for row in after:
        if row['category'] != cat:
            continue
        prior = old[row['id']]
        suffix = ' · BOSS专属' if any(e['item_id'] in boss_ids for e in row['recipe']) else ''
        lines.append(f'| {row["name"]} | {level[row["level"]]}{suffix} | {recipe_text(row)} | {prior["gold"]}→{row["gold"]} | {prior["xp"]}→{row["xp"]} |')
lines += ['', '## 配方发生变化的项目', '', '| 菜品 | 旧配方 | 新配方 |', '|---|---|---|']
changed = 0
for row in after:
    prior = old[row['id']]
    if row['recipe'] == prior['recipe']:
        continue
    changed += 1
    lines.append(f'| {row["name"]} | {recipe_text(prior)} | {recipe_text(row)} |')
lines += [
    '',
    f'共{changed}道配方改变，46道料理均按统一公式重新评估基础收益；其余配方已满足规则，保留其构成。图鉴中的相应菜品简介已同步。',
    '',
    '## 验证与边界',
    '',
    '- 新增 `validate_recipe_workload_economy.gd`：726项通过。覆盖三/四种材料、无份数例外、不同熟成度下的配方唯一性、每道菜10组客单变化、实际组合匹配与签名、真实地区敌人血量/掉落、采集量、实际BOSS三份掉落、酿酒/研磨产量分摊、真实上菜结算。',
    '- 使用既有正式场景回归教程按键、教学地图路线、普通/精英/BOSS客单、甜品、履带上菜、UI配方图标与收益反馈、祝福、夜间事件。结果见同目录测试日志。',
    '- 旧收益动画精确断言未隔离池饱饱的随机骰子小费，可能随机失败；测试已使用无被动角色隔离基础结算，骰子行为不变。',
    '- 本轮未更改菜单制度、敌人血量或来客间隔；旧耐心与订单权重公式保持，仅根据新的配方构成自然更新。',
    '- 金币和经验曲线是可试玩的初版平衡，不宣称真人效率或每分钟经济已被实测证明。肉类的走位风险、素材稀缺性和自动化成型后的收益仍需组员试玩反馈。',
    '- 个别现有场景测试退出仍有ObjectDB/资源释放诊断，与行为断言分开记录。',
]
output = PROJECT / 'Docs' / '料理配方与基础收益重制_2026-12-07.md'
output.write_text('\n'.join(lines) + '\n', encoding='utf-8')
assert len(after) == 46
for row in after:
    if row['level'] < 2:
        continue
    assert len({e['item_id'] for e in row['recipe']}) == row['level'] + 1
    assert sum(e.get('count', 1) for e in row['recipe']) == row['level'] + 1
print(f'Wrote {output}; 46 dishes, {changed} changed recipes')
