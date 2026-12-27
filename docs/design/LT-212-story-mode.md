# LT-212: Story mode (draft)

Status: **draft, revision 3** (2026-12-27). Docs only, no implementation tasks yet. Every part is
marked **DECIDED** (the owner said it; quoted) or **OPEN** (options with a recommendation).
Revision 2 folded in the owner's answers of rounds 1-2 (campaign shape, Skirmish, buyer pay, beam
modes, imprinted wings, people); revision 3 folds in rounds 3-4 (wing timing, Darkness, imprint
table, drawbacks, the story first mode, buyer arrivals, wave hints and scouting, squads, veterans,
people stream) and reopens the mode-switching rules for a wider discussion (D11).

Inputs:

- The owner's story outline of 2026-12-20 (quoted in §0).
- Two directions the owner picked from brainstorm run 2: "Три скупщика и реликвии" and "Автор
  писем — глава культа" (§0).
- Brainstorm reports `.data/lovecraft-td/brainstorm/2026-12-20-lt-212-story-mode-run2.md` (ids
  `H1`-`H8`, `C1`-`C41`) and `2026-12-20-lt-212-story-mode.md` (run 1). Not-picked ideas appear
  below as options, with their brainstorm id in brackets.
- Round-2 brainstorm reports (same folder): `2026-12-24-lt-212-room-unlocks.md` (run 3, H6 beam
  modes), `2026-12-27-lt-212-A-beam-modes.md` (round A: C16, H6 tide calendar, C29, C11, C19),
  `2026-12-27-lt-212-B-rooms-around-modes.md` (round B: H1 imprinted wings),
  `2026-12-27-lt-212-C-people-buyers.md` (round C: H3, C9/H2). Ids in brackets below name them as
  "A-C29", "B-H1", "C-H3" and so on.
- The day phase this builds on: `docs/design/LT-211-base-building.md` (rooms, unlock tree, people,
  rifleman-only start, 20 waves, no day timer). Where the story needs something LT-211 did not
  decide, or decided differently, the part is OPEN and §9 lists the conflict.

Current game facts used here (checked in `data/` and `sim/`):

- One run of 20 waves (`data/waves.json`), no saves, no chapters.
- Relics: 4 kinds in `data/economy.json` (`bone` $5, `amber` $15, `idol` $50, `star_stone` $200,
  rare). Enemies drop them as tokens that fly to the relic counter. They can be **sold by day from
  the first day** (`sell_relics`, whole stack at a fixed price). No other use exists.
- Rifleman tower: $50 plus 2 riflemen (hire $20 each in Skirmish; no hiring in story mode,
  D-18). Starting gold $300 (LT-211 NQ2).
- Allied units exist (`SimAlly`, the Summoning Circle's ghouls), so allied night-gaunts would
  reuse them; they move freely, not on routes.
- Today's beam (`economy.json` `lighthouse.beam`) already has a side: mundane towers in it fire
  faster and never miss (`fire_interval_mult` 0.8, `ignore_miss`), occult towers are weaker
  (`power_mult` 0.7). Only the Dynamite crew is ground-only (`targets: ground`); every other tower
  hits flyers, and the Summoning Circle's level-3 b (Byakhee) is built to hit flyers. Night-gaunts
  are the only flyers, first on night 9 (LT-211 §5).

Out of scope: implementation tasks, code, art, balance numbers beyond rough examples.

## 0. Decisions (owner)

The outline, verbatim (2026-12-20):

> "Итак что я думал: в Инсмут приезжает профессор со своим помощником, потому что ему писал письма
> один из местных и рассказывал про возникновение некоего морского культа. Сюжетно они пытаются
> найти человека который им писал письма, но не успевают до темноты, а ночью из города начинают
> лезть твари. Они убегая от тварей спасаются на маяке куда из зовет смотритель, говоря о том что
> свет маяка отпугивает тварей. Нулевая волна - это скриптованная заставка(возможно в виде комикса)
> где одна из тварей доходит до маяка и смотритель убивает ее из ружья. У твари обнаруживается одна
> из реликвий которая потом отображается в фонде реликвий(счетчике реликвий). Профессор говорит что
> видимо культ набирает силу раз свет не так сильно влияет на врагов и говорит что нужно готовится к
> новой ночи. Смотритель указывает на то что втроем им не справится, надо привлекать новых
> людей-защитников а им надо где-то жить и тренироваться. Сюжетно расчищается первая комната для
> стрелков. (тут идет фаза дня, можно построить одну башню потому что есть 2 людей + начальный запас
> денег ). Потом первая волна очень простая. Сбор реликвий. ( пока реликвии не продаются еще, ибо
> некому ) Дальше днем приходят первые горожане в комнату стрелков и к ночи уже больше ресурсов для
> строительства новых башен. Вторая волна, тоже простая. На третий день к маяку приходят \"добрые
> силы\" ( возможно йитяне, но можно обсудить кто по сеттингу лучше подойдет) и предлагают закупать
> реликвии оставшиеся от набегов тварей. Появляется возможноость зарабатывать деньги с реликвий.
> Собственно дальнейший сюжет планироволось строить на то что: а) днем к нам приходят новые
> люди/странники/добрые силы и у нас открываются возможности к новым комнатам-постройкам и мы
> привлекаем больше людей. Нужно продумать нелинейность - чтобы после 3-4 дня можно было бы разные
> ветки построек развивать, нужно продумать как именно работает игровая механика привлечения
> людей/беженцев и тп и тд."

DECIDED from the outline:

- D-1 Cast and premise: a professor and his assistant come to Innsmouth because a local wrote him
  letters about a new sea cult; they fail to find him before dark, creatures come out of the town,
  the keeper calls them into the lighthouse, "свет маяка отпугивает тварей".
- D-2 Wave 0 is a scripted scene ("скриптованная заставка(возможно в виде комикса)"): one creature
  reaches the lighthouse, the keeper shoots it, it carries the first relic, which then shows in the
  relic counter.
- D-3 Day 1: the professor says the cult is gaining strength; the keeper says three people are not
  enough; the first room for riflemen is cleared as a story beat; the player can build **one
  tower** ("есть 2 людей + начальный запас денег").
- D-4 Night 1 "очень простая", relics collected but **not sold** ("пока реликвии не продаются еще,
  ибо некому").
- D-5 Day 2: the first townsfolk come to the riflemen room, so night 2 has more to build with.
  Night 2 "тоже простая".
- D-6 Day 3: "добрые силы" come and buy relics: relics start earning money from day 3.
- D-7 Later days: new people, wanderers and good forces arrive by day, opening new rooms, which
  draw more people. After day 3-4 the player can grow **different room branches**
  ("нелинейность").

DECIDED from the brainstorm picks (labels verbatim):

- D-8 "Три скупщика и реликвии": three buyers instead of one: a Miskatonic scholar possessed by
  the Yith (pays in blueprints and lore), Zadok Allen's smugglers (pay in recruits), Nodens'
  servants (pay in favour; high favour makes night-gaunts stop attacking and fly for the player).
  The buyer the player courts drives the branch. Each relic is a daily decision: **sell** (gold,
  but feeds a second doom counter that thickens later waves), **bait** (placed on a hex, pulls a
  front toward it) or **ammo** (spent at night as a one-shot special round). What each buyer
  gives was revised in round 2: D-12 (gold plus favour), D-14 (the first favour reward is a beam
  mode), D-18 (later rewards are people bonuses).
- D-9 "Автор писем — глава культа": the letters were bait; the cult needs the professor. Night
  waves bend toward the room he sleeps in. By day the assistant can go into town after a letter
  clue, at a risk. The final choice is what the professor reveals; the ending is computed from the
  choices accumulated over the campaign.

DECIDED in round 1 (owner's form answers, labels verbatim):

- D-10 Campaign shape: "Одна история, 20 ночей (Recommended)". One 20-night campaign in 4 acts of
  5 nights; an act ends in a title card and a save point; everything persists (rooms, people,
  relics, gold, favour, doom). Uses LT-211's 20 waves.
- D-11 Today's single run: "Оставить как «Схватку» (Recommended)". It stays as a separate
  **Skirmish** mode, open from the start, on LT-211 rules (money only, all rooms by gold, relics
  sold from day 1). It remains the balance lab's control arm.
- D-12 What buyers pay: "Золото + расположение (Recommended)". Every sale pays gold to whichever
  buyer takes it and adds **favour** with that buyer; favour thresholds (example: 3 / 6 / 10 relics
  sold) give that buyer's rewards (D-14, D-18).
- D-13 Anti-air in every branch. The owner did not pick a branch scheme in round 1 and asked for a
  brainstorm: "Давай подумаемм над балансом как раскрывать комнаты оптимальнее,можешь привлечь
  brainstorm workflow". Hard constraint, verbatim: "Стоит учитывать то что в любой ветке должны
  быть башни против летающих, достаточно эффективные, или же возможность эффективном комбинации
  нескольких башен так чтобы любая ветка была б хороша проти любого типа врагов".

DECIDED in round 2 (four brainstorms; labels and text verbatim):

- D-14 The branch core is the **beam mode**: "Режимы луча" (run 3, H6). Each buyer's first favour
  reward is a mode of the lighthouse beam: the smugglers' **flare** (magnesium flashes ground
  flyers for a moment, so ground-only towers such as Dynamite can hit them), the Yith scholar's
  **lens** (flyers in the beam are slowed and revealed, and take more damage), Nodens' **horn**
  (some night-gaunts turn into allies; the share grows with favour). Changed in round 4: the first
  buyer to arrive gives its mode as a story gift, not for favour (D-25).
- D-15 How modes are used: "Режим на 5 ночей (Recommended), Тьма как четвёртый режим, Изъян у
  каждого режима" (round A: C16, H6, C29, C11). The owner first asked about one mode per wave
  ("надо дать возможность менять режимы луча, чтобы одну волна - один режим, другую - другой? как
  считаешь?"); the orchestrator advised switching only among owned modes, and the owner chose the
  5-night lock. So:
  - at each save point the player lights one owned mode; it holds for the whole 5-night act;
  - **Darkness** is a fourth mode: the beam is off for the act, creatures move faster, occult
    towers deal double damage. It mirrors today's beam, which helps mundane towers and weakens
    occult ones. It is learned at the letter writer's reveal (D-22, D7);
  - every mode has a **drawback**: it helps one enemy type (owner's example: the flare makes
    night-gaunts faster), so no mode is always best. The drawbacks are set in D-24.

  Round 4 **reopened** the lock: the owner asked to discuss the switching rules separately, with
  wider options (quoted under "Reopened" below; variants in D11). The 5-night lock stays the
  working assumption in this note until then.
- D-16 Hidden wave: "давай скрытую волну, кто-то из скупщиков в качестве бонуса может дать больше
  предположений. Но нужно чтобы были альтернативные способы разведки" (round A, C19). The wave
  composition is not shown fully in advance; one buyer's bonus gives more hints; there are other
  ways to scout. Round 4 settled both: every buyer hints its own side (D-27), and three scouting
  ways are open to all (D-28).
- D-17 Rooms: "Крылья с отпечатком (Recommended)" (round B, H1). Four **core rooms** (Keeper's
  quarters, Boathouse, Lamp shed, Shooting range) are bought for gold only and do not depend on the
  mode. The other LT-211 rooms fold into three **wing rooms**; a wing takes the **imprint** of the
  mode lit when it is built and opens a different tower pair for each mode; the buyer who granted
  that mode sells its imprint cheaper. Every imprint table must hold that branch's answer to flyers
  (D-13). This replaces the LT-211 room tree in story mode only; Skirmish keeps LT-211 (D-11).
- D-18 People: "Кол-во / эффективность / без людей (Recommended), Расписание прибытия" (round C,
  H3 and C9/H2). In story mode people **cannot be bought for gold** (the owner's round-2 message:
  people "приходили фиксированным числом в маяк, но один из торговцев( например контрабандист )
  позволял бы привлекать больше людей по своим каналам"). A fixed base stream arrives; a visible
  **arrival schedule** shows who comes in the next nights, and buyers can change it. Favour tier 1
  is the mode (D-14), so the people bonuses sit at tiers 2-3: the smugglers add people (extra rows
  on the schedule); the scholar's lore lets upgraded towers run with one fewer crew and lets one
  crew man two adjacent towers; Nodens gives crewless defenders (night-gaunt allies, sea
  sentinels).
- D-19 Dropped: a "dormant tower" safety net for towers left without crew. The owner asked: "А как
  может башня остаться без людей? мы ж строим с людьми?" Answer recorded: a tower is built from
  people already in the reserve, so it cannot be left unmanned unless people can be lost (B3,
  recommended no). Not needed.
- D-20 Veterans: "Ветераны мне нравятся" (round C, C14/H7). A person who serves several nights on
  a tower becomes a veteran. The effect is set in D-30. A related owner idea, squads of people that
  can be recalled or evolved into a tower by day ("Еще надо подумать про идею когда ты строишь
  расчет людей а днем его можно убрать, или эволюционировать в башню"), is set in D-29.

DECIDED in rounds 3-4 (owner's form answers; labels and text verbatim):

- D-21 Wing timing: "С 6-й ночи, навсегда (Recommended)". Wing rooms can be built only from save
  point 1 (night 6), once a mode is lit; an imprint is fixed for good. Act 1 is core rooms only
  (D6).
- D-22 Darkness: "После раскрытия автора писем". Darkness is learned at the letter writer's reveal
  (E1) as the cult's secret; it cannot be lit before (D7).
- D-23 Imprint table: "Принять, лаборатория поправит (Recommended)". The draft table is the
  starting point; the balance lab rearranges cells (D5).
- D-24 Drawbacks: "У каждого свой враг (Recommended)". Flare: night-gaunts fly faster. Lens: more
  Deep Ones at sea. Horn: cultists rush the land side. Darkness: every creature moves faster (D8).
- D-25 Story first mode: "Сюжетный первый режим". Raised because a player could reach save point 1
  with no mode (modes cost 3 relics, relics drop at random, Darkness comes only at the reveal), so
  no wing could be built. The first buyer to arrive gives its mode as a story gift in exchange for
  the wave-0 relic. Every player therefore owns one mode before night 6; the other two buyers'
  modes still come by favour (C3, C8).
- D-26 Buyer arrival: "По одному, первый — случайный". One buyer a day on days 3, 4 and 5, in an
  order that changes between playthroughs; the first one gives the story mode (D-25), so the first
  branch varies by run. Cost: the arrival and gift scene must be written for each of the three
  buyers (C1).
- D-27 Wave hints by buyer, the owner's own design: "А как у нас работают скупщики? мы можем
  сделать вариант когда Ноден знает только про морских, контрабандисты - только про наземных, с
  города, а Йитянин - знает и то и другое, но гораздо хуже и даёт подсказки с высокой долей
  ошибок?" Then when hints start: "С первой продажи, точнее с расположением (Recommended)". A buyer
  hints about its side from the first relic sold to it, and more accurately as favour grows: Nodens'
  servants the sea side only, the smugglers the land side (from the town) only, the Yith scholar
  both sides but much less reliably, with a high share of errors that falls as favour grows (D9,
  D12). This replaces D-16's "one buyer gives more hints".
- D-28 Scouting for everyone: "Прожектор (Recommended), Слухи от помощника, Признаки на поле". The
  Searchlight shows the next group on its side; the assistant's day trip can bring a rumour about
  the next night instead of a letter clue (story or tactics); signs on the board (foam, birds, fog)
  hint at the composition without numbers. Not taken: spending a relic for a revelation (D9).
- D-29 Squads: "Дешёвое семя (Recommended)". Free people placed as a squad on a hex fight at night
  and stay; by day the player recalls them for free or pays the tower's price to turn the squad
  into that kind's tower on that hex (B7).
- D-30 Veterans, the owner's own design: "Башня бьет сильнее процентов на 50 за каждого ветерана в
  ней. Возникает интересный баланс - после бонуса ученого можно оставить 2х ветеранов в башне чтобы
  увеличить урон а можем снять одного ветерана и перевести на другую башню". A tower deals +50 %
  damage per veteran in its crew; a person becomes a veteran after 3 nights on one tower (a
  starting number for the lab). People can be moved between towers by day (implied by the owner's
  example; the transfer rule is OPEN, B8) (B6).
- D-31 People stream: "Растёт: 1 → 2 → 3 в день (Recommended)". About 1 person per dawn in act 1,
  2 in the middle, 3 at the end, about 40 in all before smuggler rows; the lab tunes the numbers
  (B5).

Reopened in round 4 (not a decision): the mode-switching rules, including the 5-night lock of D-15
and the old question of a mode earned mid-act. The owner: "Давай правила включение режима обсудим
отдельно с большими вариантами". Variants in D11.

From LT-211 (approved, not reopened here): rooms are bought by day for gold and open towers and
people; people are the crew reserve, no wage, no losses; only the rifleman is open at the start;
20 waves; no day timer. In **story mode** D-17 replaces the room tree, and D-18 replaces dawn
arrivals by beds and hiring for gold (§9); Skirmish keeps all of LT-211.

## 1. The story in one paragraph

One campaign of 20 nights in 4 acts of 5, saved at the end of each act. Night 0 is a comic: the
professor and the assistant flee to the lighthouse, the keeper kills a creature, the first relic
drops. Days 1-2 teach the base: one rifle tower, then the first townsfolk on the arrival schedule
(people come by themselves, about 1 a dawn at first and 3 by the end; gold cannot buy them). From
day 3 one buyer arrives a day, in an order that changes each playthrough; the first one takes the
wave-0 relic and gives its beam mode (flare, lens or horn) as a story gift, so every player owns a
mode before night 6. Every later sale pays gold and favour; favour brings the other buyers' modes
and people bonuses: more people (smugglers), fewer crew per tower (scholar), crewless defenders
(Nodens). The working rule is that at each save point the player lights one owned mode for the
next 5 nights (the switching rules are reopened for discussion, D11); Darkness joins the choice
once the letter writer is unmasked. Wing rooms, from night 6, take the lit mode's imprint for good
and open the towers that work with it, so the branch is the sequence of modes lit while the wings
were built; every mode helps one enemy type, and every branch keeps an answer to flyers. Waves are
only partly known: each buyer hints at its own side (Nodens the sea, the smugglers the land, the
Yith both but often wrong), and the Searchlight, the assistant's rumours and signs on the board
fill the gap. People placed as squads fight and can later become towers; people who serve 3 nights
on a tower become veterans, and each makes it hit 50 % harder. Meanwhile the assistant follows the
letters into town; the clues show that the letter writer leads the cult and wants the professor.
The last night is the cult's full assault, and the professor's final choice, weighed by everything
done before (doom, favour, clues), picks the ending.

## 2. Story beat timeline

Recommended options applied where a beat depends on an OPEN part (marked "rec."). Waves follow the
LT-211 §5 curve (one new thing per night). Mode lighting follows the working 5-night lock (D-15,
reopened in D11).

| day / night | beat | what unlocks |
|---|---|---|
| night 0 | comic: arrival, failed search, flight, keeper's call, the keeper shoots the creature | relic counter, first relic |
| day 1 | professor: "the cult grows stronger"; keeper: "we need people"; riflemen room cleared | rifleman tower; one tower affordable |
| nights 1-5 | **act 1**: today's plain beam; core rooms only (D-21); about 1 person per dawn (D-31) | squads of free people (D-29) |
| night 1 | wave 1, very easy (land) | relic drops (no sale) |
| day 2 | first townsfolk arrive, as the arrival schedule shows (D-18) | arrival schedule visible; no hiring for gold |
| night 2 | wave 2, easy (sea front appears) | |
| day 3 | first buyer arrives, one of the three at random (D-26); takes the wave-0 relic and gives its beam mode (D-25) | relic sale for gold + favour; that buyer's hints on its side (D-27) |
| day 4 | second buyer arrives (D-26); assistant's first trip into town (a letter clue or a rumour, D-28) | second buyer's favour and hints; relic ammo (rec.) |
| day 5 | third buyer arrives (D-26) | third buyer's favour and hints; relic bait (rec.); doom counter visible |
| about days 5-8 | 3 relics to a second buyer (draft threshold, C8) | that buyer's mode owned |
| after night 5 | **save point 1**: the player lights the gifted mode or another owned mode for nights 6-10 (no Darkness yet) | wing rooms open (D-21), imprinted by the lit mode |
| nights 6-10 | **act 2**; about 2 people per dawn; flyers from night 9, met by the act's mode and its wings; letter clues pile up; first veterans | favour tier 2 (6 relics): first people bonus |
| about day 10 | reveal: the letters were bait, the writer leads the cult (time set by clues, rec.) | Darkness learned (D-22); professor's room choice starts to matter (rec.) |
| after nights 10 and 15 | **save points 2 and 3**: the player may light another owned mode or Darkness; wings built from now take its imprint | |
| days 11-19 | **acts 3-4**: today's waves 1-10 (LT-211 §5); about 3 people per dawn in act 4; late visitors; possible rescue of the assistant | favour tier 3 (10 relics); remaining wings |
| night 20 | finale: the cult's full assault, then the professor's choice | ending |

## 3. (a) Opening and wave 0

DECIDED: D-1 to D-4.

### A1 OPEN: form of wave 0

1. **Comic panels over the frozen board** (6-10 still panels, click to advance, then the board
   with one relic in the counter). Cheapest; matches the owner's "возможно в виде комикса".
2. **Scripted scene on the board**: the camera follows one creature walking the land path, the
   keeper's shot is an effect, the relic token flies to the counter. Uses game assets; more
   scripting.
3. **Mixed**: panels for the town and the flight, then the last 10 seconds on the board (the
   creature, the shot, the relic flying into the counter), so the counter is taught in the real UI.

Recommended: **3**. The relic counter is a game element; showing the relic fly into it once is the
tutorial for it. Risk: two presentation tools for one scene.

### A2 OPEN: who the "2 people" of day 1 are

The rifle tower needs 2 riflemen. The outline says "есть 2 людей".

1. **The professor and the assistant crew the first tower.** Literal reading. When townsfolk arrive
   on day 2 they take over, freeing the assistant for trips from day 4.
2. **Two riflemen given by the story** (keeper's old friends, or two townsfolk who fled with them).
   The professor and assistant stay out of combat.
3. **The keeper and the assistant**; the professor never fights.

Recommended: **1**. It explains why the assistant is free only from day 4 and keeps the cast small.
Risk: the two story characters look like interchangeable crew in the UI.

### A3 OPEN: the riflemen room versus LT-211's built-in Keeper's quarters

LT-211 has the Keeper's quarters built in from the start, opening the rifleman. The outline has a
riflemen room "cleared" on day 1.

1. **Same room, story presentation**: the Keeper's quarters are the riflemen room; on day 1 a panel
   shows it being cleared. No rule change.
2. **A separate free story room** ("Barracks") cleared on day 1 that gives the riflemen's beds,
   while the Keeper's quarters house only the cast.
3. **The player builds it**: on day 1 the riflemen room is the only room on offer, at a token cost.

Recommended: **1**. No conflict with LT-211, no new room. Risk: none for play; the cleared room
must look different before and after.

### A4 OPEN: starting gold in story mode

LT-211 starts with $300, which buys a rifle tower plus several rooms. The outline says one tower.

1. **Story start $90**: one rifle tower ($50) with the two free crew, plus $40 left (a level-2
   upgrade). Matches "одну башню" exactly; skirmish keeps $300.
2. **Keep $300**, but on day 1 only the rifleman and no room are on offer (rooms arrive with the
   story). Gold carries into day 2.
3. **$150**: one tower and one cheap core room (people cannot be hired in story mode, D-18).

Recommended: **1**. The outline's one-tower day is a teaching beat; $300 would make it a choice
the player does not yet understand. Risk: the lab must check that night 1-2 are safe with one
tower (LT-211 §5 targets a rifleman-only bot losing 0 of 20 seeds before wave 10).

## 4. (b) People and refugees

DECIDED: D-5, D-7, D-18, D-19, D-20, D-29, D-30, D-31; LT-211 §4 (no wage; no losses; free people stand as
temporary night posts) where D-18 does not replace it.

### B1 DECIDED: how people arrive (D-18)

- **Fixed base stream on a visible arrival schedule** (round C, C9/H2). A board, readable from
  day 2, lists the coming dawns and who arrives (how many, of which kind). The base rows are fixed
  and cannot be bought. Story visitors (D-7) appear on it as named rows.
- **Buyers change the schedule**: the smugglers' favour adds rows (tiers 2-3); the other buyers'
  bonuses are crew efficiency and crewless defenders (§5 C3), not rows.
- Not taken: per-room dawn arrivals up to beds (LT-211 rule, kept in Skirmish), a dawn queue of
  groups to admit (run 2 H2), the professor's letters (run 2 C5/H8), lamp colour deciding arrivals
  (run 2 H1; the beam modes took its place).

### B2 DECIDED: no hiring for gold in story mode (D-18)

People come only from the arrival schedule, story visitors and the smugglers' extra rows. Skirmish
keeps LT-211's hiring.

### B5 DECIDED: size of the base stream (D-31)

**Grows by act**: about 1 person per dawn in act 1, 2 in acts 2-3, 3 in act 4 (about 40 over the
campaign before smuggler rows). Rows of a kind whose room is not built yet wait at the dock until
it stands (round C, H2 patch), so no one is wasted. Numbers are examples; the lab tunes them and
checks that a branch without the smugglers can still man the towers that hold night 9. Not taken:
a flat 1 per dawn (about 20), a flat 2 per dawn (about 40).

### B6 DECIDED: what a veteran does (D-20, D-30)

- A person who serves **3 nights on the same tower** becomes a veteran (3 is the lab's starting
  number). This note assumes nights served in a squad on one hex count too and carry over if the
  squad evolves (B7); the owner has not said it, and B8 lists it for confirmation.
- **Each veteran in a tower's crew adds +50 % damage**: a 2-crew tower with two veterans deals
  +100 %.
- People can be **moved between towers by day** (implied by the owner's example). Whether a moved
  veteran keeps the status is OPEN (B8).
- **Interplay with the scholar's bonus** (tier 2: upgraded towers need 1 fewer crew, D-18): a
  2-crew tower can then run on 1 veteran (+50 %) and free a person, or keep 2 veterans (+100 %).
  This reading takes a tower's normal crew as its maximum and the scholar's bonus as lowering the
  minimum only; the owner's example ("оставить 2х ветеранов в башне") fits it.
- Not taken: a veteran counting as 2 crew (round C, H7 patch), a veteran crewing a second kind of
  tower; wounds and named people (rest of H7), since people are not lost (B3).
- Risk: +50 % per veteran snowballs the earliest towers far more than the +10 % that revision 2
  flagged. The lab tests ×2 and ÷2 of the bonus and of the 3 nights next to the baseline (local
  rule: double or halve first), and checks the scholar's crew bonuses plus veterans do not make the
  late game trivial.

### B7 DECIDED: squads that can be recalled or evolved into a tower (D-29)

The owner's idea, built on today's **reserve posts** (`data/crew.json` `post`: 2 crew, a weak
rifle, gone at dawn). **A squad is a cheap seed**: free people of one kind are placed as a squad on
a hex (no gold); it fights at night like a post and stays where it is. By day the player recalls it
for free (the people go back to the reserve) or pays the tower's gold price to **evolve** it into
that kind's tower on the same hex (riflemen -> Rifleman, harpooners -> Harpooner, sappers ->
Dynamite crew, initiates -> Summoning Circle). A squad can evolve only into a tower its rooms have
opened, so wings and imprints still decide which towers exist (D-17). Veterans in the squad carry
over as veterans of the new tower, each adding +50 % damage from its first night (B6). For the
player: try a position for a night at no cost, then commit gold where it worked.

Not taken: every tower starting as a squad; only veteran squads evolving. Risk: a free fighting
squad on every hex can replace towers; the lab keeps squad damage at today's post level, checks
squads do not hold night 9 alone (a rifle squad hits flyers weakly, so the anti-air rule D-13 is
unchanged), and checks that squads do not farm veterans for free (veteran squads standing in
safe spots, then evolving).

### B8 OPEN: moving people between towers

D-30 implies that people move between towers by day. What a move does to veteran status:

1. **The status belongs to the person**: a veteran keeps it on any tower of its kind; only the
   count toward it (3 nights on one tower) restarts on a move. Matches the owner's example of
   moving a veteran to strengthen another tower.
2. **Kept, but no bonus on the first night** at the new tower (settling in). Moves cost something,
   so crews are not reshuffled every day.
3. **Lost on a move**: the bonus belongs to the post, not the person. Strongly discourages moves,
   which goes against the owner's example.

Also to confirm: nights in a squad on one hex count toward veteran status (assumed in B6; the
alternative is that only tower nights count, which makes squads a pure trial position).

Recommended: **1**, with squad nights counting. Simplest to show and fits the owner's example.
Risk: veterans become a pool
that is reshuffled every dusk toward tonight's threat (a hint-driven chore); option 2 is the
fallback if the lab or playtests see that.

### B3 OPEN: can people be lost

1. **No losses** (LT-211), except story events (the assistant captured, E3). A tower then can
   never stand unmanned, so no safety net for unmanned towers is needed (D-19).
2. **Losses when the lighthouse is hit**: each creature that reaches the lighthouse kills one man
   of the reserve; people become a second life bar (run 1 C1).
3. **Losses only on story nights** (the reveal, the finale).

Recommended: **1**. Keeps LT-211; the doom counter and the cult's hunt already add pressure. Risk:
no emotional weight on people.

### B4 OPEN: the professor's day action

The assistant's trip into town is decided (D-9). The professor:

1. **Only picks the room he sleeps in** (needed for D-9's "waves bend toward his room", E2).
2. **Plus hypotheses (C12/H5)**: each day he offers 2 theories from the relics collected ("Deep
   Ones fear fire"); the chosen one unlocks its counter rooms and a bonus while it is tested.
3. **Plus letters** (run 2 C5/H8: each letter brings a group 2 days later).

Recommended: **1**. The buyers and the assistant already give two daily decisions. Risk: the
professor is passive in play; option 2 is the strongest later addition.

## 5. (c) Buyers and the relic economy

DECIDED: D-4, D-6, D-8, D-12, D-14, D-18, D-25, D-26, D-27.

### C1 DECIDED: when the three buyers arrive (D-25, D-26)

**One a day, on days 3, 4 and 5, in an order that changes between playthroughs.** The first to
arrive takes the wave-0 relic and gives its beam mode as a story gift (D-25), and starts hinting at
its side at once (the gift counts as the first sale, D-27). So the first branch varies by run, and
on days 3-4 the first buyer has no rival. Cost: the arrival and gift scene is written three times,
once per buyer, and the day-3 to day-5 dialogue must read in any order. Not taken: all three on
day 3; the second and third buyers gated by conditions.

### C2 OPEN: what the Yith buyer is

The owner: "возможно йитяне, но можно обсудить". The pick D-8 has a Yith-possessed Miskatonic
scholar. Since D-26 he is no longer always the first buyer; the question is only his form.

1. **The Yith-possessed scholar** (a Miskatonic man whose mind the Great Race swapped).
2. **The Yith openly** (a cone-shaped being through a time window): stranger, harder to draw.
3. **Mi-Go** (fungi from Yuggoth, buy relics for study): canon, but menacing rather than kind.

Recommended: **1**. Human figure, no new creature art, keeps the Yith idea. Risk: "good forces"
read as ambiguous, which suits the setting.

### C3 DECIDED: what each buyer pays (D-12, D-14, D-18)

Every sale pays today's gold price to whichever buyer takes it and adds favour with that buyer.
Favour tiers (example: 3 / 6 / 10 relics sold to one buyer):

| buyer | tier 1 | tier 2 (6) | tier 3 (10) |
|---|---|---|---|
| Zadok's smugglers | flare mode; its wing imprints cheaper | extra rows on the arrival schedule | more extra rows |
| Yith scholar | lens mode; its wing imprints cheaper | upgraded (level 2+) towers need 1 fewer crew | one crew mans two adjacent towers |
| Nodens' servants | horn mode; its wing imprints cheaper | crewless defenders: sea sentinels | crewless defenders: night-gaunt allies each night (C4) |

**Tier 1 depends on arrival order (D-25).** The first buyer to arrive gives its tier 1 (the mode)
at once, for the wave-0 relic; that relic counts as its first favour, so its tiers 2 and 3 still
sit at 6 and 10 relics. The other two buyers give their mode at a favour threshold, drafted at 3
relics; whether that number should change now that one mode is free is OPEN (C8). On top of the
table, **every buyer hints at its own side of the coming waves** from its first sale, more
accurately as favour grows (D-27, D12). Which bonus sits at tier 2 and which at tier 3 is a draft;
the lab may swap them. Dropped from revision 1: the scholar's
room blueprints and letter clues, the smugglers' recruits of roomless kinds and cheaper mundane
rooms (replaced by the modes and the people bonuses). Risk: gold is the same everywhere, so the
choice is about the tiers; the lab checks that no buyer is always best.

### C4 OPEN: Nodens' night-gaunts

Revision 1 asked whether Nodens' favour stops night-gaunts attacking or makes them fight for the
player. The horn mode (D-14) and the crewless defenders (D-18) now cover most of it: the horn
turns a share of each wave's night-gaunts into allies, and a later tier gives allied night-gaunts.

1. **Horn share plus allies**: under the horn a share of each wave's night-gaunts switches sides
   (example 1 in 3, growing with favour); tier 3 adds 2-3 allied night-gaunts every night, in any
   mode. Night-gaunts keep spawning.
2. **Top favour stops night-gaunts spawning at all.** The flying threat vanishes for that player.
3. **Horn share only**, no allies at tier 3 (tier 3 is another sea sentinel).

Recommended: **1**. Allies reuse `SimAlly`; flyers stay a threat for the other branches' balance.
Risk: option 2 would make the anti-air rule (D-13) meaningless for Nodens players; the lab checks
option 1 does not make the late game trivial.

### C5 OPEN: rivalry between buyers

1. **No rivalry; scarcity decides.** Any relic can go to any buyer; there are too few relics to
   fill all three, so focus is the choice.
2. **Selling to one lowers the other two** a little (H3), so the player commits.
3. **A pledge on day 5**: the player picks a patron; the others still buy, without favour.

Recommended: **1**. Readable, no punishment, mixed builds possible. Since D-27, spreading sales
also buys hints on more sides, so focus and spread both have a price. Risk: a player who spreads
evenly reaches no top reward; the UI must show the thresholds.

### C6 OPEN: the doom counter (selling thickens later waves)

1. **Thresholds**: every $X of relics sold raises doom one step; each step adds one extra enemy
   group to the following nights, announced ("the sea is restless").
2. **Smooth**: each sale adds a small % of enemy HP to the following waves.
3. **Ending only**: doom changes no wave, only the finale and the ending.

Recommended: **1**. Visible and felt; a step can also feed the ending (E4). Example: a step per $150
sold, at most 5 steps. Risk: a doom that is too soft makes selling always right; too hard makes
it always wrong. The lab sets the step.

### C7 OPEN: when bait and ammo become available

The owner only said relics are not sold before day 3.

1. **One new verb per day**: sale day 3, ammo day 4, bait day 5, each taught by whichever buyer
   arrives that day (the order is random, D-26, so the teaching line is written per buyer).
2. **All three on day 3**, taught by the first buyer.
3. **Ammo from night 1** (the keeper's old trick), sale day 3, bait day 4: relics have a use before
   the buyers come.

Recommended: **1**. Matches the "one new thing per night" curve. Risk: relics pile up unused on
nights 1-2, which is what the outline describes anyway.

### C8 OPEN: favour threshold for the other two modes

The first mode is a gift (D-25); the other two buyers' modes come by favour. Revision 2 drafted 3
relics for every buyer's mode, when no mode was free.

1. **Keep 3 relics.** A second mode often arrives in act 1 or early act 2, so save point 1 or 2
   offers a real choice; a third is easy too (see D2).
2. **Raise to 5 relics.** The gifted mode carries most players through act 2; a second mode is a
   real commitment to a second buyer.
3. **Rising price: the second mode costs 3 relics, the third 6**, whichever buyers give them.
   Mixing all three becomes a late, costly goal.

Recommended: **1**. Simplest, and before the reveal (no Darkness yet) a player with only the gift
has no choice at save point 1, so a cheap second mode keeps save points meaningful. Risk: with the
gift plus two cheap modes everyone owns all three by act 3; the lab counts modes owned per act
across seeds, and option 3 is the fallback.

## 6. (d) Branching after day 3-4

DECIDED: D-7 (different room branches after day 3-4), D-13 (anti-air in every branch), D-14 (beam
modes), D-15 (5-night lock, Darkness, drawbacks; the lock reopened, D11), D-16 (hidden wave),
D-17 (imprinted wings), D-21 to D-25 and D-27, D-28 (round 3-4 answers below).

### D1 DECIDED: what a branch is (D-14, D-15, D-17)

- **Beam modes.** Flare (smugglers), lens (scholar), horn (Nodens), each the buyer's tier-1
  reward (the first buyer to arrive gives it as a story gift, D-25), plus Darkness from the reveal
  (D-22). Act 1 runs on today's plain beam. Working rule: at each save point (after nights 5, 10,
  15) the player lights one owned mode for the next 5 nights; it cannot change inside the act. The
  owner reopened this rule for a wider discussion (D11), so the round-2 "not taken" list (switching
  every night, the tide calendar) is back among the variants there.
- **Rooms.** Core rooms, gold only and the same in every branch: Keeper's quarters (Rifleman,
  riflemen), Boathouse (Harpooner, harpooners), Lamp shed (Searchlight), Shooting range (Rifleman
  L3 b Gangsters). Three wing rooms take the imprint of the mode lit when they are built: **Powder
  store** (folds in Powder store, Watch gallery, Gun yard), **Library** (Library, Tillinghast's
  laboratory, Observatory), **Ritual chamber** (Sigil room, Shrine, Ritual chamber; the Shrine's
  night luck becomes part of it in every imprint). Each wing is built once; an imprint opens a
  tower pair (D5). The buyer who granted the lit mode sells that imprint cheaper.
- **The branch** is therefore the order of modes lit while the wings were built: a player who
  builds the Powder store under the flare in act 2 and the Library under the lens in act 3 gets a
  mixed set. Example: all three wings under one mode gives that mode's full set.
- Not taken in round 2 (owner's list): fewer floors per branch (run 3 H4), leased rooms repossessed
  on betrayal (run 3 H7), refugee columns; the buyers-gate-story-rooms scheme of revision 1.

### D2 OPEN: can one campaign own every mode

One mode is a gift (D-25) and the other two are cheap (3 relics, C8), so owning all three is easy;
the limits are one lit mode per act (working rule, D11) and three wings.

1. **Nothing locked; acts and relics limit it**: a player may own all three modes, but only three
   acts light a mode and each wing is imprinted once; tiers 2-3 of all buyers are out of reach
   (relics run short, about one and a half buyers' full rewards).
2. **At most two modes per campaign**: the third buyer stops dealing once two modes are owned.
3. **Exactly one mode**, chosen by a pledge (C5 option 3).

Recommended: **1**. The branch already comes from the order of lit modes; no extra lock is needed.
Risk: a strong player mixes everything; acceptable.

### D3 OPEN: visitors after day 5

1. **Mixed**: a few fixed story days (the reveal, the finale) plus visitors triggered by state
   (a buyer's favour threshold, a relic kind held, the assistant's clues).
2. **All scripted by day**: simple to write and test, the same every run.
3. **All triggered by state**: every run different, harder to test.

Recommended: **1**. Risk: triggered visitors need the lab's bot to reach each trigger.

### D4 OPEN: extra branch levers (not in v1 unless the owner wants one)

1. **None in v1**; the beam modes and wings are the branch.
2. **Keeper's heir (C18/H7)**: around day 10 the wounded keeper passes the light to one of 3 named
   residents (a fisherman: harpoons and the sea front; a gangster: guns and gold; an initiate: the
   occult and sanity); the heir gives a bonus and colours the ending.

Recommended: **1**. Risk: none for v1; option 2 is a good chapter-2 idea. (Revision 1's third
option, the beam colour, became the beam modes, D-14.)

### D5 DECIDED: first imprint table (D-23; the lab tunes it)

Rifleman, Harpooner and Searchlight come from core rooms in every branch. The wings share out the
other 7 towers plus the Marksman upgrade (the Watch gallery's, now in the Powder store). The owner
accepted this draft as the starting point; the lab rearranges cells:

| wing | flare | lens | horn | Darkness |
|---|---|---|---|---|
| Powder store | Dynamite crew + Coast battery | Marksman + Coast battery | Dynamite crew + Marksman | Dynamite crew + Coast battery |
| Library | Necronomicon + Resonator | Necronomicon + Silver Key Gate | Necronomicon + Silver Key Gate | Necronomicon + Resonator |
| Ritual chamber | Elder Sign + Silver Key Gate | Elder Sign + Summoning Circle | Summoning Circle + Resonator | Elder Sign + Summoning Circle |

Each mode's full set (all three wings under it) and its answer to flyers (D-13):

- **Flare** (no Marksman, no Circle): grounded flyers take Dynamite's blasts; the Coast battery,
  Necronomicon and Elder Sign hit them anyway.
- **Lens** (no Dynamite, no Resonator): slowed, revealed flyers fall to Marksman and Necronomicon.
- **Horn** (no Coast battery, no Elder Sign): converted night-gaunts plus the Circle's Byakhee
  (level 3 b, built for flyers) and Marksman.
- **Darkness** (no Marksman, no Silver Key Gate): Necronomicon, Elder Sign and the Circle at
  double occult damage.

Every set also has the core Rifleman, which hits flyers. Properties of the draft: each set has one
tower that hits flyers on its own, not only through the mode (round B, H1 patch); Dynamite never
stands as a set's only flyer answer without the flare.

Lab notes (known weak spots to fix while tuning):

- Two full sets differ by 4 towers (8 items, 6 per set, so 4 is the most possible), except flare
  and Darkness, which differ by only 2 (Silver Key Gate against Summoning Circle).
- Necronomicon is in every set; the lab moves it if it dominates.
- Darkness is learned only at the reveal (D-22), so its column is used only for wings built in acts
  3-4 (or late act 2).
- The lab checks each set against the night-9 wave (3 night-gaunts) and later flyer waves, and
  rearranges cells if one set loses more than 3 of 20 seeds above the others.

### D6 DECIDED: wing rooms before the first mode is lit (D-21)

**Wings open only from save point 1** (night 6), when a mode is lit; act 1 is core rooms only; an
imprint is fixed for good. Every player has a mode by then (the story gift, D-25). Act 1 has only
3 towers (Rifleman, Harpooner, Searchlight); LT-211 §5 targets a rifleman-only bot losing 0 of 20
before wave 10, so nights 1-5 are safe. Not taken: wings under the plain beam with a weak neutral
imprint re-imprinted once later; re-imprinting any wing for gold at any time.

### D7 DECIDED: who grants Darkness, and when (D-22)

**Learned at the letter writer's reveal** (E1), as the cult's secret: an occult option for the
second half. Before the reveal a save point offers only owned buyer modes, so save point 1 may
offer one mode only (the gift) unless a second was bought (C8). The reveal's timing (E1, rec.
clue-driven, day 7 to day 12) decides whether Darkness can first be lit at save point 2 or 3. Not
taken: free for everyone from save point 1; a buyer's reward. Risk: the lab must still check
Darkness is not always best for an occult build (round A, C29 kill rule).

### D8 DECIDED: each mode's drawback (D-24)

Every mode helps one enemy type, one the branch's own towers can answer (round A, C11 patch):

- **Flare**: night-gaunts fly faster between flashes (owner's example; Dynamite and the battery hit
  them while grounded).
- **Lens**: the light lures Deep Ones, more and faster on the sea front (Harpooner, Coast battery).
- **Horn**: the call enrages Dagon's cultists, faster on the land front (Dynamite, Marksman).
- **Darkness**: every creature moves faster and mundane towers lose the beam's help (built in).

Not taken: every mode strengthening flyers; a gold cost per act instead of an enemy buff. Risk: a
drawback that hits flyers beyond the branch's answer breaks D-13; the lab checks every mode's own
threat (kill: a branch loses more than 3 above the others from night 9). The drawbacks now also
meet the side hints (D-27): the lens' extra Deep Ones come on the side Nodens hints at, the horn's
cultists on the side the smugglers hint at.

### D9 DECIDED: hidden waves, buyer hints and scouting (D-16, D-27, D-28)

Waves are not fully shown in advance. By default the player sees which fronts are active tonight
(land, sea, air) and the first group; the rest is hidden.

**Buyer hints, by side** (the owner's design, D-27). Each buyer starts hinting after the first
relic sold to it (for the first buyer, the wave-0 relic of D-25, so from day 3), and hints grow
more accurate with favour:

- **Nodens' servants**: the sea side only.
- **Zadok's smugglers**: the land side only (rumours from the town).
- **The Yith scholar**: both sides, but much less reliable, with a high share of wrong hints that
  falls as his favour grows.

What a hint shows at each favour level and how the Yith's errors work are OPEN (D12). A player who
courts one buyer sees one side well; the Yith trades accuracy for coverage.

**Scouting open to everyone** (D-28):

- **The Searchlight** (core room, every branch): a lit Searchlight shows the next group on its side
  before it arrives.
- **The assistant's rumour**: his day trip can bring a rumour about the next night instead of a
  letter clue, a choice between story (E1) and tactics.
- **Signs on the board**: sea foam, birds, fog and the like hint at the composition without
  numbers.

Not taken: one buyer giving all the extra hints (revision 2's draft), spending a relic for a
revelation. Risk: the Searchlight becomes a must-build; the lab checks a player without it is not
blind. Hints matter most if the mode can react to them, which ties D9 to the switching discussion
(D11).

### D11 OPEN (reopened): when and how a mode is lit or switched

The owner: "Давай правила включение режима обсудим отдельно с большими вариантами". The 5-night
lock of D-15 ("Режим на 5 ночей") stays the working assumption in this note, but it is open again,
together with revision 2's question of a mode earned in the middle of an act (now: the story gift
comes on day 3, three nights before save point 1). This is a separate discussion with the owner;
the variants below come from brainstorm round A (ids in brackets) and are not yet put to him as a
form. Each says what it means for the player and how it fits the hidden waves (D-16), the side
hints (D-27) and the wings' imprint (D-17, D-21: a wing takes the mode lit on the day it is built).

1. **Lock per act** (A-C16, the working rule). At each save point one owned mode (or Darkness) is
   lit for 5 nights. Player: one plan per act, read from the hints and the drawbacks. Hidden waves:
   the mode is a bet on 5 nights the player has not seen; buyer hints (mostly about tonight) help
   building, not the mode. Imprint: clean, one imprint per act, the branch reads as a story of
   acts. Sub-variant: the first mode may be lit as soon as it is gifted (day 3), later ones wait
   (revision 2's D10 option 2, A-H6 patch).
2. **Tide calendar** (A-H6). At each save point the player sets a primary and a secondary mode; a
   calendar shown in advance runs the primary on about 3 nights and the secondary on about 2, and
   the player may swap the two slots once per act. Player: planned variety without daily choice.
   Hidden waves: the calendar is known, the waves are not, so the swap is the reaction. Hints: the
   swap is when they pay off. Imprint: needs a rule; the mode lit on the build day works, so the
   calendar shapes the branch.
3. **Calendar default with a paid override** (A-C15 patch). Each night the calendar or dial sets a
   free mode; the player may override it for oil or gold. Player: a rhythm with an escape hatch.
   Hidden waves and hints: an override is the answer to a bad hint. Imprint: the player pays to
   override on the day a wing is built, so the branch costs gold. Kill (round A): overrides on more
   than 70 % of nights, or never.
4. **Daily switching for a price**. At each dusk the player picks any owned mode; keeping
   yesterday's is free, a switch costs gold (example: $40). This is the owner's first wish ("одну
   волна - один режим, другую - другой") with a price, close to A-C7's per-night price. Player: a
   daily decision read from tonight's hints and signs, in a game of daily decisions. Hidden waves
   and hints: they become the core of the choice; the side hints and the drawbacks pull against
   each other every night. Imprint: a player can switch for one day just to imprint a wing, so the
   switch price is also an imprint price; the branch is "which modes you own and when you built".
5. **Per-night fuel cost** (A-C7). Any owned mode any night, but every night lit costs oil or gold
   (cheapest for the first, gifted mode); the plain beam is free. Player: an economy question each
   night (gold for towers or for light). Hidden waves and hints: as variant 4, plus the option to
   save money on quiet nights the hints promise. Imprint: as variant 4. Risk: fuel that is too
   cheap makes it variant 4 without the decision, too dear makes everyone stay on the plain beam.
6. **Mid-night swap** (A-C17). One mode at dusk plus one live swap during the night, at a cost (a
   few seconds of dark, or 1 lighthouse HP). Player: an active night, a reaction to what comes out
   of the fog. Hidden waves: the swap is the direct answer to surprises, which lowers the value of
   hints. Imprint: the dusk mode of the build day. Adds a night-time input the game does not have
   yet.
7. **Two-faced lamp** (A-H1). The lamp has a land face and a sea face; each gets an owned mode (or
   Darkness) and each lit face takes 1 crew. Can combine with variant 1 or 4. Player: two modes at
   once, one per front. Hints: fits D-27 best, since Nodens hints the sea and the smugglers the
   land, so each face is read from its own buyer. Imprint: needs a rule (a wing's side, or the
   face the player names). Risk: flyers need a fixed side (round A patch: about 80 % from the sea),
   and it doubles the mode balance work.

Recommended for the discussion: **4, daily switching for a price**, tested against **1**. The
owner first asked for a mode per wave, and since D-27 the hints are daily and per side, so a daily
mode choice is what makes them worth having; the price keeps the branch (each wing still takes one
imprint for good). Risk: the "plan for an act" feel of the lock is lost, the imprint becomes a
one-day switch, and the lab must show switching is a decision (round A, C16 experiment: a bot that
picks once per 5 nights against one that picks nightly; kill if the lock costs no losses, or the
nightly bot switches every night). Variant 7 is the strongest addition if the owner wants more.

### D12 OPEN: what a buyer's hint shows

D-27 sets who hints at what and that accuracy grows with favour. Not yet: what a hint contains and
how the Yith's errors look.

1. **Detail grows with favour; Yith errors hidden.** First sale: tonight's enemy kinds on that
   side. Tier 1-2: counts and order. Tier 3: tomorrow's night as well. The Yith gives the same
   lines for both sides, each wrong with a chance that falls with favour (example 50 % at the
   first sale, 30 % at tier 2, 15 % at tier 3); wrong lines are not marked. Flyers count on the
   side they come from.
2. **Hints are about the next act**, given at the save point, not about tonight. Fits the 5-night
   lock (D11 variant 1) but not daily choices.
3. **As 1, but the Yith marks his confidence** ("уверен" / "сомневаюсь"), and the doubtful lines
   are the wrong ones more often. Less frustrating, and fewer surprises.

Recommended: **1**. Daily detail suits a game of daily decisions, and hidden Yith errors keep his
"much worse" real. Risk: flyers' side must be readable, or night-gaunts fall between Nodens and
the smugglers; if flyers mostly come from the sea, Nodens covers air too, and the lab checks that
is not too strong. Option 2 becomes the right one if D11 keeps the 5-night lock.

## 7. (e) The letter writer and the endings

DECIDED: D-9.

### E1 OPEN: when the writer is revealed

1. **Clue-driven with a latest day**: the assistant's trips gather clues; 3 clues reveal him early
   (as soon as day 7); otherwise the reveal comes on day 12.
2. **Fixed mid-campaign** (day 10).
3. **At the finale** only.

Recommended: **1**. Gives the assistant's trips a purpose. Since D-22 the reveal also teaches
Darkness, so an early reveal (by day 10) lets Darkness be lit at save point 2, a late one only at
save point 3; and since D-28 each trip spent on a rumour delays the reveal. Risk: early reveal
changes the second half's text; two variants to write.

### E2 OPEN: how "waves bend toward the professor's room" works

Rooms are inside the lighthouse; the lighthouse has a land path (west) and a sea path (east), and
annexes have a side.

1. **Front weight**: each day the player picks his room; a land annex pulls extra enemies to the
   land front (for example +30 %), a sea annex to the sea front; a floor room inside the tower
   draws more flyers instead. From the reveal on.
2. **Snatchers**: a new kind of cultist in some waves heads for the lighthouse; if one reaches it,
   the professor is wounded (loses his next day action).
3. **Story nights only**: bending happens on the reveal night and the finale.

Recommended: **1**. A daily layout choice from existing systems (fronts, flyers). Risk: the player
may always pick the safest front; the lab checks the choice varies.

### E3 OPEN: the risk of the assistant's trip

1. **Captured, then a rescue night**: a failed trip (for example 1 in 4) means a special night
   where holding a front to dawn frees him; he is never lost for good.
2. **Wounded**: he misses the next 2 days.
3. **Lost for good**: no more trips; changes the ending.

Recommended: **1**. A story event rather than a punishment. Risk: a rescue night is new content.

### E4 OPEN: endings

The ending is computed from accumulated choices (D-9). Brainstorm runs assumed a setting rule
that the Old Ones are only delayed, never defeated; the owner has not said it.

1. **3 final choices x doom high/low = up to 6 short epilogues.** Final choices: the professor
   reveals the truth (the cult gets the ritual, the light holds this time), reveals a false ritual
   (the cult is broken, the professor marked), or burns his notes (the cult loses its prize, the
   town is lost). Low or high doom changes how much survives.
2. **One ending per dominant buyer** (Yith, smugglers, Nodens) plus a fail ending.
3. **One fixed ending** with small text variants.

Recommended: **1**, with every ending a delay, never a victory over the Old Ones. Risk: 6 epilogues
to write (2-4 panels each).

### E5 OPEN: who the letter writer is

1. **A Marsh** (the family that brought the cult to Innsmouth in Lovecraft's story): canon, fits.
2. **An original character** (a respected local, the harbour master).
3. **Someone the player has met** (a townsman who came to the riflemen room on day 2).

Recommended: **1**. Risk: players who know the story may guess early; option 3 is a stronger twist
but needs that character to exist on screen.

## 8. (f) and (g): what persists, and the current single run

DECIDED: D-10, D-11.

### F1 DECIDED: campaign shape (D-10)

One 20-night campaign in 4 acts of 5 nights. Everything persists (rooms, people, relics, gold,
favour, doom); an act ends in a title card and a save point, where the player also lights the
next act's beam mode (D1). Uses LT-211's 20 waves as they are. A run of 2-3 hours needs saving,
which the game does not have yet. Not taken: separate chapters with partial carryover, short
chapters cut from the 20 waves.

### F2 OPEN: what happens when the lighthouse falls

1. **Retry from the last dawn** (autosave every dawn, besides the act save points).
2. **Retry from the start of the act** (the D-10 save point only).
3. **Fail forward**: the story goes on with a loss (a room destroyed, people gone).

Recommended: **1**. Least frustrating. Risk: a player can retry a night until lucky; fine for a
story mode. Option 2 costs nothing extra but replays up to 5 nights.

### G1 DECIDED: the current single run (D-11)

Kept as a separate **Skirmish** mode, open from the start, as LT-211 v1 (money only, all rooms by
gold in LT-211's tree, hiring for gold, relics sold from day 1, today's single beam). It stays the
lab's control arm. Not taken: unlock after the story, drop it.

### G2 OPEN: does Skirmish get the story's rules

1. **No**: Skirmish stays LT-211 (sale only, no doom, no buyers, no beam modes, no wings).
2. **Relic verbs only** (sell, bait, ammo, doom), one buyer.
3. **All mechanics** (buyers, modes, wings, arrival schedule) without the story text.

Recommended: **1** for v1. Risk: the story's best mechanics are not in the mode most played in
tests; revisit after the story ships.

## 9. Conflicts with LT-211

Story mode only; Skirmish keeps LT-211 whole (D-11).

| LT-211 | story mode | where |
|---|---|---|
| Starting gold $300 | one tower on day 1 | A4 |
| Keeper's quarters built in | a riflemen room "cleared" on day 1 | A3 |
| Relics sold from day 1 | no sale before day 3 | DECIDED D-4 |
| 13-room unlock tree, all by gold (NQ3) | 4 core rooms by gold plus 3 wing rooms (from night 6) imprinted by the lit beam mode | DECIDED D-17, D-21, D-23 |
| One beam that helps mundane towers | beam modes (flare, lens, horn; the first a story gift) and Darkness (from the reveal), one per 5-night act for now | DECIDED D-14, D-15, D-22, D-25; switching rules reopened, D11 |
| Arrivals at dawn, +1 per people room up to beds | fixed base stream growing 1 -> 2 -> 3 a dawn on a visible arrival schedule; smugglers add rows | DECIDED D-18, D-31 |
| Hiring for gold while the room stands | no hiring for gold | DECIDED D-18 |
| One person = one crew, crew per tower fixed | veterans (+50 % damage each); people move between towers by day; scholar's crew bonuses; Nodens' crewless defenders | DECIDED D-18, D-30; transfer rule B8 |
| Free people stand as night posts, gone at dawn | squads that stay and can be recalled or evolved into towers | DECIDED D-29 |
| Wave composition known before dusk | waves partly hidden; buyer hints by side, Searchlight, rumours, signs | DECIDED D-16, D-27, D-28; hint detail D12 |
| No losses | assistant capture | E3 |

## 10. Questions for the owner

Most blocking first. Each line: the question in plain words, the options, the recommendation
first.

- Q1. When and how a beam mode is lit or switched (the owner asked for a separate discussion with
  wider options; seven variants in D11): pay a little gold to switch at any dusk, keeping the mode
  is free (rec., tested against the current lock) / one mode per 5-night act, as now / a tide
  calendar with a main and a second mode / a calendar default with a paid override / a gold cost
  for every night the beam is lit / one swap during the night / separate modes on the land and the
  sea face of the lamp.
- Q2. How many relics a buyer needs before he gives his beam mode, now that the first buyer gives
  his for free: 3, so a second mode often comes before night 6 or 10 (rec.) / 5, so the gifted mode
  carries most of the first half / 3 for the second mode and 6 for the third, whoever gives them.
- Q3. What a buyer's hint about tonight's wave says: little at first (which enemy kinds), counts
  and order with more favour, tomorrow's night at top favour; the Yith scholar's wrong hints look
  like the right ones (rec.) / hints describe the next 5 nights, given at the save point / as the
  first, but the Yith says when he is unsure.
- Q4. Moving a veteran to another tower: he stays a veteran, only the 3-night count of a newcomer
  restarts, and nights in a squad count toward it (rec.) / he stays a veteran but gives no bonus
  on his first night there / he loses the status.
- Q5. Can one playthrough own all three modes: yes, but only 3 acts light a mode and each wing is
  set once, so the mix is limited (rec.) / at most two modes / exactly one, by a pledge.
- Q6. Nodens' night-gaunts: under the horn a share of each wave's night-gaunts switches sides,
  and top favour adds 2-3 allied night-gaunts every night (rec.) / top favour stops night-gaunts
  coming at all / only the horn share.
- Q7. Selling relics strengthens the enemy: every ~$150 sold adds one extra enemy group to later
  nights, announced (rec.) / each sale adds a little enemy health / it affects only the ending.
- Q8. Rivalry between buyers: none, there are too few relics for all three so focus is the choice
  (rec.) / selling to one lowers the other two / on day 5 the player pledges to one patron.
- Q9. When relics get their other uses: sale day 3, one-shot ammo day 4, bait day 5, each taught by
  the buyer who arrives that day (rec.) / all on day 3 / ammo from night 1, before anyone buys.
- Q10. How "the cult hunts the professor" works at night: the player picks his room each day and
  more enemies come at that side of the lighthouse (rec.) / a new kidnapper enemy that wounds him
  if it gets through / only on two story nights.
- Q11. When the letter writer is unmasked (this also teaches Darkness): as soon as the assistant
  finds 3 clues, at latest day 12 (rec.) / always on day 10 / only at the finale.
- Q12. Endings: 3 final choices (tell the truth, give a false ritual, burn the notes) each in a
  better and a worse version depending on how much was sold, up to 6 epilogues, all of them only
  delaying the Old Ones (rec.) / one ending per favoured buyer / one fixed ending.
- Q13. What goes wrong on the assistant's trip into town: he can be captured and is freed by
  holding a special night (rec.) / he is wounded and misses 2 days / he can be lost for good.
- Q14. Day 1 money: just enough for one rifle tower, $90 (rec.) / today's $300 but nothing else
  on sale on day 1 / $150.
- Q15. Who mans the first tower on day 1: the professor and the assistant (rec.) / two riflemen
  who fled with them / the keeper and the assistant.
- Q16. The riflemen room: the keeper's own quarters, shown being cleared (rec.) / a separate free
  barracks / a cheap room the player builds on day 1.
- Q17. Wave 0: comic panels, then the last seconds on the game board with the relic flying into
  the counter (rec.) / comic only / a scene played entirely on the board.
- Q18. What the Yith buyer looks like: a Miskatonic scholar whose mind the Yith took over (rec.) /
  the Yith themselves through a time window / the Mi-Go, fungi from beyond who study relics.
- Q19. Who the letter writer is: a member of the Marsh family, who brought the cult to Innsmouth
  (rec.) / a new character such as the harbour master / a townsman the player already met on
  day 2.
- Q20. Later visitors: a few fixed story days plus visitors triggered by what the player did
  (rec.) / all on fixed days / all triggered.
- Q21. Can people die: no, only the assistant's capture as a story event (rec.) / each creature
  that reaches the lighthouse kills one / only on story nights.
- Q22. The professor's own daily action: only choosing where he sleeps (rec.) / also picking a
  theory each day that opens matching rooms / also writing letters for help.
- Q23. Losing the lighthouse: retry from the last dawn (rec.) / from the start of the 5-night act
  / the story goes on with a loss.
- Q24. Does Skirmish get the story's new rules (buyers, beam modes, wings): no (rec.) / relic uses
  and doom only / everything.
- Q25. Extra branch ideas for v1: none (rec.) / the keeper's heir around day 10.
