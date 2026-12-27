const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const html = fs.readFileSync(path.join(__dirname, '..', 'index.html'), 'utf8');
const pureCode = html.match(/\/\/<PURE>([\s\S]*?)\/\/<\/PURE>/);
assert.ok(pureCode, 'index.html should expose its pure calculation block');
const context = vm.createContext({});
vm.runInContext(pureCode[1], context);

test('an area without completed training has no measured level', () => {
  assert.equal(context.twinAreaLevel(0, null).name, 'Tohum');
});

test('fewer than three completed courses remain in observation stage', () => {
  assert.equal(context.twinAreaLevel(2, 0.95).name, 'Gözlem aşaması');
});

test('area levels follow the documented post-test thresholds', () => {
  assert.equal(context.twinAreaLevel(3, 0.59).name, 'Temeller güçleniyor');
  assert.equal(context.twinAreaLevel(3, 0.6).name, 'Gelişiyor');
  assert.equal(context.twinAreaLevel(3, 0.8).name, 'Güçlü');
});

test('learning metadata requires a measurable-length goal and a supported focus', () => {
  assert.equal(context.validLearningMetadata('x'.repeat(10), 'kavramsal_beceri'), true);
  assert.equal(context.validLearningMetadata('é'.repeat(240), 'belirtilmedi'), true);
  assert.equal(context.validLearningMetadata('x'.repeat(9), 'belirtilmedi'), false);
  assert.equal(context.validLearningMetadata('Birinci derece denklemleri çözer.', 'unknown'), false);
  assert.equal(context.validLearningMetadata('x'.repeat(241), 'belirtilmedi'), false);
});

test('each eligible completed course contributes one unique branch', () => {
  const contents = [
    { id: 'a', cat: 'ders', status: 'onaylı', author: 'peer' },
    { id: 'a', cat: 'ders', status: 'onaylı', author: 'peer' },
    { id: 'b', cat: 'ders', status: 'bekliyor', author: 'peer' },
    { id: 'c', cat: 'ders', status: 'onaylı', author: 'student' },
    { id: 'd', cat: 'hobi', status: 'onaylı', author: 'peer' }
  ];
  const done = { a: { post: 0.8 }, b: { post: 0.9 }, c: { post: 1 }, d: { post: 0.7 } };
  const lessons = context.completedTwinCourses(contents, done, 'ders');
  assert.deepEqual([...lessons].map(course => course.id), ['a', 'c']);
});

test('course catalog groups only approved lessons and orders them by lesson number', () => {
  const contents = [
    { id: 'b', status: 'onaylı', learningPathSlug: 'unity', learningPathTitle: 'Unity', learningPathOrder: 2 },
    { id: 'draft', status: 'bekliyor', learningPathSlug: 'unity', learningPathTitle: 'Unity', learningPathOrder: 3 },
    { id: 'a', status: 'onaylı', learningPathSlug: 'unity', learningPathTitle: 'Unity', learningPathOrder: 1 },
    { id: 'solo', status: 'onaylı', learningPathSlug: null }
  ];
  const paths = context.groupLearningPaths(contents);
  assert.equal(paths.length, 1);
  assert.deepEqual([...paths[0].lessons].map(lesson => lesson.id), ['a', 'b']);
});

test('course progress handles completion and an empty course', () => {
  const progress = context.learningPathProgress(
    [{ id: 'a' }, { id: 'b' }, { id: 'c' }],
    { a: { post: 0.8 } }
  );
  assert.equal(progress.completed, 1);
  assert.equal(progress.total, 3);
  assert.equal(progress.percent, 33);
  assert.equal(context.learningPathProgress([], {}).percent, 0);
});

test('demo answer scoring preserves its local-only correct-answer behavior', () => {
  const result = context.scoreDemoAnswers(
    [{ a: 2 }, { a: 0 }, { a: 1 }],
    [2, 1, 1]
  );
  assert.equal(result.score, 2 / 3);
  assert.deepEqual([...result.correctness], [true, false, true]);
  assert.throws(() => context.scoreDemoAnswers([{ a: 0 }], []), error => error.name === 'RangeError');
});

test('parallel question forms require five complete A/B pairs', () => {
  const questions = Array.from({ length: 5 }, (_, index) => [
    { form: 'A', pair: index + 1 },
    { form: 'B', pair: index + 1 }
  ]).flat();
  assert.equal(context.validParallelQuestions(questions), true);
  assert.equal(context.validParallelQuestions(questions.slice(1)), false);
  assert.equal(context.validParallelQuestions(questions.slice(0, 8)), false);
});

test('disabled pilot routes stay hidden while support remains enabled', () => {
  const features = { dm: false, hobiDefteri: false, supportBox: true, community: true };
  for (const route of ['dm', 'topluluk', 'konu-example', 'profil-example'])
    assert.equal(context.featureRouteEnabled(route, features), false);
  assert.equal(context.featureRouteEnabled('destek', features), true);
  assert.equal(context.featureRouteEnabled('kesfet', features), true);
});

test('simulation scenarios are seeded and distinguish weak and strong like correlations', () => {
  const first = context.simulateScenarios(7, 400);
  const second = context.simulateScenarios(7, 400);
  assert.deepEqual(JSON.parse(JSON.stringify(first)), JSON.parse(JSON.stringify(second)));
  assert.ok(Math.abs(first.independent.likesQualityCorrelation) < 0.1);
  assert.ok(first.weak.likesQualityCorrelation > 0.2 && first.weak.likesQualityCorrelation < 0.4);
  assert.ok(first.strong.likesQualityCorrelation > 0.5 && first.strong.likesQualityCorrelation < 0.7);
  for (const scenario of Object.values(first)) {
    assert.ok(Number.isFinite(scenario.rawMeanGain));
    assert.ok(Number.isFinite(scenario.adjustedMeanGain));
  }
});

test('weight sensitivity reports the 70/30 ranking against itself as one', () => {
  const items = [
    { n: 8, meanG: 0.2, m: 3, meanR: 2.2 },
    { n: 30, meanG: 0.6, m: 14, meanR: 4.1 },
    { n: 12, meanG: 0.8, m: 2, meanR: 1.5 },
    { n: 2, meanG: -0.1, m: 20, meanR: 4.8 }
  ];
  const result = context.weightSensitivity(items);
  assert.deepEqual([...result.comparisons].map(row => row.weight), ['50/50', '70/30', '80/20']);
  assert.equal(result.comparisons[1].spearman, 1);
  assert.ok(result.rankings.every(row => row.contentIndexes.length === items.length));
});

test('SUS scoring reverses even items and enforces ten 1-to-5 answers', () => {
  assert.equal(context.susScore([5, 1, 5, 1, 5, 1, 5, 1, 5, 1]), 100);
  assert.equal(context.susScore([1, 5, 1, 5, 1, 5, 1, 5, 1, 5]), 0);
  assert.equal(context.susScore(Array(10).fill(3)), 50);
  assert.throws(() => context.susScore(Array(9).fill(3)), error => error.name === 'RangeError');
  assert.throws(() => context.susScore([0, ...Array(9).fill(3)]), error => error.name === 'RangeError');
});

test('pilot CSV has a UTF-8 BOM and exports only the anonymized whitelist', () => {
  const csv = context.pilotCsvText([{
    anonymous_code: '0123456789ABCDEF',
    content_code: 'ABCDEF0123456789',
    form_order: 'A>B',
    pre_score: 0.2,
    post_score: 0.8,
    hake_gain: 0.75,
    review_score: 4,
    recorded_at: '2026-12-27T12:00:00Z',
    nick: 'private-nick',
    email: 'private@example.com',
    age: 17,
    user_id: 'private-user-id'
  }]);
  assert.ok(csv.startsWith('\uFEFF'));
  for (const privateValue of ['private-nick', 'private@example.com', 'private-user-id'])
    assert.equal(csv.includes(privateValue), false);
  assert.match(csv, /"A>B"/);
  assert.match(csv, /"ön_puan"/);
});
