import fs from 'node:fs/promises';
import { SpreadsheetFile, Workbook } from '@oai/artifact-tool';

const root = 'D:/NP/NewDrunkeryRealtime/NewDrunkeryRealtime';
const outputDir = `${root}/outputs/blessing_review`;
await fs.mkdir(outputDir, { recursive: true });

const gd = await fs.readFile(`${root}/Scripts/Progression/BlessingDefs.gd`, 'utf8');
const rx = /"id":\s*&"(blessing_\d+)"[\s\S]*?"title":\s*"([^"]+)"[\s\S]*?"type":\s*&"([^"]+)"[\s\S]*?"description":\s*"([^"]+)"/g;
const all = [];
for (const m of gd.matchAll(rx)) all.push({ id: m[1], title: m[2], type: m[3], description: m[4] });
if (all.length !== 87) throw new Error(`Expected 87 current blessings, found ${all.length}`);

const oldRecommendations = {
  blessing_008: ['合理摸鱼', '开局前惩罚持续过久，而且后半段收益只是回到正常以上一点。', '每日开局前 45 秒移速与工作效率 -10%；之后提升至 +30%，并在营业开始时立即结束惩罚。', '缩短负面等待，强化后半段回报', '中'],
  blessing_015: ['懒惰之手', '15 秒不上菜才给 5 金，触发条件与奖励都太低，忙碌时几乎没有存在感。', '连续 12 秒未完成上菜后获得 12 金，并恢复 2 点魔力；再次触发需等待 8 秒。', '救场与暂时停顿都有价值', '中'],
  blessing_028: ['不浪费', '只有组合失败且产出垃圾时返还最后一份食材，触发很少，收益也偏小。', '组合失败时返还最后放入的两份非酒水食材中的一份，并使垃圾暂时不会阻挡下一次放置。', '降低失误成本，同时保留失败反馈', '中'],
  blessing_032: ['盘点时间', '15% 不扣库存且有 15 秒冷却，触发不稳定，长期收益不明显。', '从食材箱取料时有 25% 概率不扣库存；触发后冷却 8 秒。', '让高频取料场景能感受到效果', '中'],
  blessing_034: ['稳步作业', '需要站定 1 秒，而料理区通常需要持续走位，15% 加成不足以弥补等待。', '站定 0.6 秒后，切菜与研磨效率 +30%；移动后保留 0.5 秒。', '仍奖励稳定操作，但不要求长时间停手', '中'],
  blessing_035: ['流水线意识', '需要附近两台料理台同时工作，触发位置和时机都苛刻，15% 也偏低。', '附近至少一台料理台工作时效率 +20%；两台以上时提升至 +35%。', '适配单人与多人布局', '中高'],
  blessing_043: ['粗磨起步', '只有进入粗磨后才加速，覆盖研磨后半段，且增幅一般。', '达到粗磨后效率 +40%，并使当前研磨进度额外推进 8%。', '让中段节点产生即时反馈', '中高'],
  blessing_048: ['耐心招待', '点单完成后只增加 8% 等餐时间，玩家很难感知差异。', '接单完成后该客人的等餐耐心 +18%，并立即恢复少量已损耐心。', '让服务动作产生清晰的安全垫', '中高'],
  blessing_052: ['清台有方', '必须完成整位客人的全部订单，而且只恢复其他客人 5% 耐心，触发晚且奖励低。', '完成一位客人的全部订单后，其他等待上菜客人恢复 10% 耐心；当前最危险客人额外恢复 5%。', '强化救场价值', '中高'],
  blessing_057: ['近身回报', '近距离命中才恢复 2% 生命，3 秒冷却让数值几乎不可见。', '近距离轻攻击命中恢复 4% 最大生命；连续命中同一目标时冷却降至 1.5 秒。', '鼓励承担风险换取续航', '中'],
  blessing_060: ['狩猎路线', '只在战斗区中心击杀才扩大吸引范围，实际战斗常发生在边缘。', '战斗区任意位置击杀都会扩大掉落吸引范围；中心击杀时额外恢复 1 点魔力。', '降低位置限制，保留中心奖励', '中'],
  blessing_063: ['破甲余波', '需要对精英或 BOSS 使用重击，之后只有一次 +15% 伤害，收益不够明显。', '重击精英或 BOSS 后，其接下来 3 秒受到伤害 +25%。', '让重击成为明确的开战信号', '中高'],
  blessing_072: ['魔力回响', '25% 概率只返还 1 点且 6 秒冷却，面对高消耗技能时回报偏低。', '消耗魔力后有 30% 概率返还 1 点；消耗 5 点以上时返还 2 点。每 5 秒最多触发一次。', '与新魔力经济直接联动', '中高'],
  blessing_073: ['节约施法', '只覆盖低于 3 点的技能，适用面窄，持续时间加成不容易观察。', '消耗 3 点或以下的技能效果持续时间 +40%；每次触发额外返还 1 点魔力。', '让低费技能形成稳定路线', '中高'],
  blessing_077: ['余量管理', '每点魔力 2 金，闭店才结算，收益小且不改变玩法。', '闭店时每剩余 1 点魔力获得 4 金，并按剩余比例恢复少量声望。', '给保留魔力带来明确取舍', '中'],
};

const newBlessings = [
  ['魔力', '余火储能', '在魔力低于 30% 时', '冲刺消耗降低 1 点，技能效果不变。', '魔力恢复速度降低 10%。', '让低魔力阶段仍有机动手段', '中'],
  ['魔力', '满槽开工', '魔力达到上限时', '下一次切、烤或磨获得额外起始进度；触发后消耗 2 点魔力。', '不能连续触发。', '把满魔力转化为备菜爆发', '中高'],
  ['魔力', '回流阀门', '每次消耗至少 4 点魔力时', '有概率返还 2 点魔力。', '触发后短时间内不能再次触发。', '支持高费技能路线', '中'],
  ['魔力', '冲刺蓄能', '冲刺成功穿过敌人或危险区域后', '恢复 1 点魔力。', '料理区内不触发。', '鼓励把冲刺用于战斗和赶路', '中'],
  ['魔力', '采集回响', '完成采集时', '按采集难度恢复少量魔力，并有概率额外获得一份食材。', '采集点刷新速度不变。', '连接采集与魔力循环', '中'],
  ['魔力', '战利品供能', '击杀普通敌人时', '有概率掉落短暂存在的魔力碎片，拾取恢复魔力。', '碎片不会在料理区生成。', '让战斗补充料理区资源', '中'],
  ['魔力', '大招预热', '大技能能量达到 50% 以上时', '小技能消耗降低 1 点。', '大技能释放后效果暂停一段时间。', '鼓励围绕大招安排技能节奏', '中高'],
  ['魔力', '短咒回声', '小技能命中目标或成功作用于设施时', '下一次小技能效果增强。', '连续触发有上限。', '让小技能更有存在感', '中'],
  ['服务', '先安抚再上菜', '客人耐心低于一半时开始上菜', '本次上菜额外恢复一部分耐心。', '耐心高于一半时不触发。', '强化救急服务路线', '中高'],
  ['服务', '空桌急救', '桌上出现脏盘且客人等待时', '清理脏盘后附近客人短暂获得耐心保护。', '只保护一次，不能叠加。', '把清台动作变成救场工具', '中'],
  ['服务', '甜点压轴', '最后一道菜为甜品时', '甜品恢复耐心的效果提高，并额外提供少量金币。', '前置菜品必须已完成。', '强化甜品作为收尾手段', '中'],
  ['服务', '错单补救', '上错菜导致收益下降时', '下一次正确上菜获得额外耐心恢复。', '不能抵消声望损失。', '让失误后仍有恢复路线', '中'],
  ['服务', '候位优先', '候位客人耐心即将耗尽时', '接待该客人的动作更快，并恢复少量耐心。', '每天触发次数有限。', '处理高压候位场景', '中高'],
  ['服务', '客人记账', '连续正确服务同一桌时', '该桌后续菜品收益和耐心恢复逐步提高。', '换桌后层数清除。', '让专注服务一桌有回报', '中'],
  ['服务', '小费转化', '完全符合熟成度上菜时', '部分额外收益转为魔力恢复。', '基础收益不额外增加。', '把精准制作转成资源', '中'],
  ['服务', '临时加单', '客人剩余一道菜且耐心充足时', '有概率追加一份简单菜品并提高总收益。', '追加订单会占用新的准备时间。', '制造池饱饱式随机决策', '中高'],
  ['服务', '空盘预案', '手持脏盘接近客人桌时', '自动显示最适合的清理或存放提示，并短暂提高移动速度。', '只提供一次短暂加速。', '减少忙乱时的操作成本', '中'],
  ['随机', '池饱饱的骰子', '每天开局时', '随机获得一项小型服务、战斗或料理强化。', '效果每天变化，无法主动选择。', '形成轻度随机构筑', '中'],
  ['随机', '好坏参半', '每完成三次上菜时', '随机获得金币、魔力或耐心恢复之一。', '也可能触发短暂移速下降。', '让连续服务有不确定反馈', '中'],
  ['随机', '翻盘牌', '声望即将减少时', '有概率将本次损失转为金币损失，并保留少量声望。', '每天只能触发一次。', '强化救场和赌徒感', '中高'],
  ['随机', '盲盒食材', '从食材箱取料时', '有概率获得随机同等级食材替代当前食材。', '不保证是订单所需食材。', '增加池饱饱式临场取舍', '中'],
  ['随机', '意外熟成', '开始烤或磨时', '随机获得一段熟成进度或短暂加速。', '结果不可预测，仍会烤糊。', '增强制作过程的戏剧性', '中'],
  ['随机', '随机客流', '新客人入座时', '有概率获得额外耐心，也有概率带来更复杂订单。', '复杂订单不降低基础收益。', '把客流变成选择压力', '中高'],
  ['随机', '福祸相依', '每天营业开始时', '随机提高一种菜品收益，同时降低另一种菜品收益。', '当天锁定，夜间刷新。', '推动菜单路线调整', '中高'],
  ['随机', '救火专员', '玩家倒地复活后', '恢复更多生命并短暂提高移动与工作效率。', '每天触发一次。', '给池饱饱明确的失败保护', '中'],
  ['随机', '紧急订单', '营业剩余时间较少时', '有概率出现高收益短订单。', '完成失败不会额外损失声望，但会占用注意力。', '制造最后阶段决策', '中'],
  ['随机', '好运连锁', '任意随机效果触发后', '下一次随机效果更容易出现，并提高少量收益。', '连续触发后逐步衰减。', '形成可追逐的随机路线', '中'],
  ['池饱饱', '服务就是魔法', '成功上菜后', '根据收益恢复少量魔力，并让下一次服务提示更明显。', '单次恢复有上限。', '把服务和魔力系统绑定', '中高'],
  ['池饱饱', '先救最急的', '场上有客人耐心低于四分之一时', '移动到该桌附近时获得加速，首次上菜额外恢复耐心。', '离开该桌后效果结束。', '强化明确的救火目标', '中高'],
  ['池饱饱', '今天也能翻盘', '当天第一次声望下降后', '获得一次免费刷新祝福或菜单的机会。', '两者只能选择其一。', '提供池饱饱特色的随机补救', '中'],
];

const weakRows = Object.entries(oldRecommendations).map(([id, v]) => {
  const current = all.find(x => x.id === id);
  return [id, current.title, current.type === 'chi_baobao' ? '池饱饱' : '通用', current.description, v[1], v[2], v[3], v[4]];
});

const workbook = Workbook.create();
const review = workbook.worksheets.add('旧祝福建议');
const catalog = workbook.worksheets.add('现有祝福目录');
const candidates = workbook.worksheets.add('新祝福候选');
const font = 'Helvetica Neue';
const dark = '#233B50';
const light = '#DCEAF1';
const amber = '#FFF1CC';
const green = '#E7F3E8';

function styleSheet(sheet, title, tab) {
  sheet.showGridLines = false;
  sheet.getRange('A1:Z200').format.font = { name: font, size: 10, color: '#1F2937' };
  sheet.getRange('B2').values = [[title]];
  sheet.getRange('B2:Z2').format.borders = { bottom: { style: 'thin', color: light } };
  sheet.getRange('B2').format.font = { name: font, size: 14, bold: true, color: dark };
  sheet.getRange('B3').values = [[tab]];
  sheet.getRange('B3').format.font = { name: font, size: 9, italic: true, color: '#64748B' };
  sheet.getRange('A:A').format.columnWidth = 2.83;
}
function header(sheet, range) {
  sheet.getRange(range).format = { fill: dark, font: { name: font, size: 10, bold: true, color: '#FFFFFF' }, horizontalAlignment: 'center', verticalAlignment: 'center', wrapText: true };
}
function body(sheet, range) {
  sheet.getRange(range).format.verticalAlignment = 'center';
  sheet.getRange(range).format.wrapText = true;
  sheet.getRange(range).format.rowHeight = 42;
}

styleSheet(review, '原有祝福：建议优先加强', '旧祝福建议');
review.getRange('B5:I5').values = [['ID', '祝福', '类别', '当前效果', '问题判断', '建议效果', '调整方向', '优先级']];
review.getRange(`B6:I${5 + weakRows.length}`).values = weakRows;
header(review, 'B5:I5'); body(review, `B6:I${5 + weakRows.length}`);
review.getRange(`B6:B${5 + weakRows.length}`).format.font = { name: font, size: 10, bold: true, color: dark };
review.getRange(`H6:H${5 + weakRows.length}`).format.fill = amber;
review.getRange('B:B').format.columnWidth = 14; review.getRange('C:C').format.columnWidth = 18; review.getRange('D:D').format.columnWidth = 12;
review.getRange('E:E').format.columnWidth = 31; review.getRange('F:F').format.columnWidth = 38; review.getRange('G:G').format.columnWidth = 34; review.getRange('H:H').format.columnWidth = 20; review.getRange('I:I').format.columnWidth = 10;
review.freezePanes.freezeRows(5);

styleSheet(catalog, '现有祝福目录（用于对照）', '现有祝福目录');
catalog.getRange('B5:F5').values = [['ID', '祝福', '类别', '当前效果', '本轮处理']];
const catalogRows = all.map(x => [x.id, x.title, x.type === 'chi_baobao' ? '池饱饱' : '通用', x.description, oldRecommendations[x.id] ? '列入加强建议' : '暂不调整']);
catalog.getRange(`B6:F${5 + catalogRows.length}`).values = catalogRows;
header(catalog, 'B5:F5'); body(catalog, `B6:F${5 + catalogRows.length}`);
catalog.getRange(`F6:F${5 + catalogRows.length}`).format.fill = green;
catalog.getRange('B:B').format.columnWidth = 14; catalog.getRange('C:C').format.columnWidth = 20; catalog.getRange('D:D').format.columnWidth = 12; catalog.getRange('E:E').format.columnWidth = 55; catalog.getRange('F:F').format.columnWidth = 18;
catalog.freezePanes.freezeRows(5);

styleSheet(candidates, '新祝福候选（待筛选）', '新祝福候选');
candidates.getRange('B5:I5').values = [['编号', '主题', '祝福名称', '触发条件', '效果', '取舍或限制', '设计意图', '强度预估']];
const newRows = newBlessings.map((x, i) => [i + 1, x[0], x[1], x[2], x[3], x[4], x[5], x[6]]);
candidates.getRange(`B6:I${5 + newRows.length}`).values = newRows;
header(candidates, 'B5:I5'); body(candidates, `B6:I${5 + newRows.length}`);
candidates.getRange(`B6:B${5 + newRows.length}`).format.horizontalAlignment = 'center';
candidates.getRange(`C6:C${5 + newRows.length}`).format.fill = light;
candidates.getRange('B:B').format.columnWidth = 8; candidates.getRange('C:C').format.columnWidth = 11; candidates.getRange('D:D').format.columnWidth = 20; candidates.getRange('E:E').format.columnWidth = 25; candidates.getRange('F:F').format.columnWidth = 31; candidates.getRange('G:G').format.columnWidth = 27; candidates.getRange('H:H').format.columnWidth = 27; candidates.getRange('I:I').format.columnWidth = 10;
candidates.freezePanes.freezeRows(5);

workbook.recalculate();
const preview = await workbook.render({ sheetName: '旧祝福建议', range: `B2:I${5 + weakRows.length}`, scale: 1, format: 'png' });
await fs.writeFile(`${outputDir}/old_blessing_review.png`, new Uint8Array(await preview.arrayBuffer()));
const xlsx = await SpreadsheetFile.exportXlsx(workbook);
await xlsx.save(`${outputDir}/NewDrunkeryRealtime_Blessing_Review.xlsx`);
console.log(JSON.stringify({ blessings: all.length, weak: weakRows.length, newCandidates: newRows.length, output: `${outputDir}/NewDrunkeryRealtime_Blessing_Review.xlsx` }));
