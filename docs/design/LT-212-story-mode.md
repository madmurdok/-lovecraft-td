# LT-212: Story mode (draft)

Status: **draft, revision 4** (2026-12-27). Docs only, no implementation tasks yet. Every part is
marked **DECIDED** (the owner said it; quoted) or **OPEN** (options with a recommendation).
Revision 2 folded in the owner's answers of rounds 1-2 (campaign shape, Skirmish, buyer pay, beam
modes, imprinted wings, people); revision 3 folded in rounds 3-4 (wing timing, Darkness, imprint
table, drawbacks, the story first mode, buyer arrivals, wave hints and scouting, squads, veterans,
people stream) and reopened the mode-switching rules; revision 4 folds in rounds 5-7 (a mode
lit each dusk for a price, replacing the 5-night lock; the other modes' price; hint detail;
veterans on the move; Nodens' night-gaunts; doom; buyer rivalry; relic uses; the cult's
kidnapper; the reveal; endings; the assistant's capture) and the owner's crew-moves idea (people
moved between towers by day, towers left empty sleep).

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
  mode), D-18 (later rewards are people bonuses). Round 6 set the doom steps (D-38), no rivalry
  (D-39) and when bait and ammo arrive (D-40).
- D-9 "Автор писем — глава культа": the letters were bait; the cult needs the professor. Night
  waves bend toward the room he sleeps in. By day the assistant can go into town after a letter
  clue, at a risk. The final choice is what the professor reveals; the ending is computed from the
  choices accumulated over the campaign. Round 7 changed how the hunt plays: a new kidnapper enemy
  instead of waves bending toward his room (D-41), so his sleeping room no longer matters; and set
  the reveal (D-42), the endings (D-43) and the trip's risk (D-44).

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
  - ~~at each save point the player lights one owned mode; it holds for the whole 5-night act~~
    **superseded by D-32** ("4. Каждый вечер за плату (Recommended)"): round 4 reopened the lock
    ("Давай правила включение режима обсудим отдельно с большими вариантами") and round 5
    replaced "Режим на 5 ночей" with a mode picked each dusk for a price;
  - **Darkness** is a fourth mode: the beam is off, creatures move faster, occult towers deal
    double damage. It mirrors today's beam, which helps mundane towers and weakens occult ones.
    It is learned at the letter writer's reveal (D-22, D7) and, since D-32, lit nightly like any
    other mode;
  - every mode has a **drawback**: it helps one enemy type (owner's example: the flare makes
    night-gaunts faster), so no mode is always best. The drawbacks are set in D-24.
- D-16 Hidden wave: "давай скрытую волну, кто-то из скупщиков в качестве бонуса может дать больше
  предположений. Но нужно чтобы были альтернативные способы разведки" (round A, C19). The wave
  composition is not shown fully in advance; one buyer's bonus gives more hints; there are other
  ways to scout. Round 4 settled both: every buyer hints its own side (D-27), and three scouting
  ways are open to all (D-28).
- D-17 Rooms: "Крылья с отпечатком (Recommended)" (round B, H1). Four **core rooms** (Keeper's
  quarters, Boathouse, Lamp shed, Shooting range) are bought for gold only and do not depend on the
  mode. The other LT-211 rooms fold into three **wing rooms**; a wing takes the **imprint** of the
  mode lit when it is built (since D-32: the mode lit for the night of its build day) and opens a
  different tower pair for each mode; the buyer who granted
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
  recommended no). Not needed. **Revived by D-45**: it was dropped only because a tower could not
  lose its crew; since the owner's crew-moves idea the player can take people off a tower by day,
  and the answer "Спит до возвращения людей (Recommended)" makes the empty tower sleep (no safety
  net needed, it is the player's own choice).
- D-20 Veterans: "Ветераны мне нравятся" (round C, C14/H7). A person who serves several nights on
  a tower becomes a veteran. The effect is set in D-30. A related owner idea, squads of people that
  can be recalled or evolved into a tower by day ("Еще надо подумать про идею когда ты строишь
  расчет людей а днем его можно убрать, или эволюционировать в башню"), is set in D-29.

DECIDED in rounds 3-4 (owner's form answers; labels and text verbatim):

- D-21 Wing timing: "С 6-й ночи, навсегда (Recommended)". Wing rooms can be built only from save
  point 1 (night 6), once a mode is lit; an imprint is fixed for good. Act 1 is core rooms only
  (D6). Since D-32 the save point is only a save and the act's title card; the day-6 gate stays.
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
  modes still come by favour, at 3 relics (C3, D-33). Since D-32 the gifted mode can be lit from
  the dusk after the gift scene.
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
  D12). This replaces D-16's "one buyer gives more hints". What a hint shows is set in D-34.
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
  example; the transfer rule is set in D-35 and D-45) (B6).
- D-31 People stream: "Растёт: 1 → 2 → 3 в день (Recommended)". About 1 person per dawn in act 1,
  2 in the middle, 3 at the end, about 40 in all before smuggler rows; the lab tunes the numbers
  (B5).

DECIDED in rounds 5-7 (owner's form answers; labels and text verbatim):

- D-32 Mode switching (the topic reopened in round 4: "Давай правила включение режима обсудим
  отдельно с большими вариантами"): "4. Каждый вечер за плату (Recommended)". At each dusk the
  player lights any owned mode (or Darkness once learned); keeping yesterday's is free, a switch
  costs gold (example $40, the lab tunes it). **Replaces D-15's 5-night lock** ("Режим на 5
  ночей"); save points stay as act ends and saves only. A wing takes the imprint of the mode lit
  for the night of its build day, so a one-day switch can buy an imprint: the switch price is also
  an imprint price. The gifted mode can be lit from the dusk after the gift scene. Switch-price
  details are OPEN (D13) (D11).
- D-33 Price of the other two modes: "3 реликвии (Recommended)". The two buyers who did not give
  the story gift each give their mode at 3 relics sold to them (C8).
- D-34 Hint content: "Точнее с расположением, ошибки Йита скрыты (Recommended)". First sale:
  tonight's enemy kinds on that buyer's side; more favour: counts and order; top tier: tomorrow
  night too. The Yith's wrong lines look exactly like right ones (example: about 50 % wrong at the
  first sale, falling to about 15 % at the top tier) (D12).
- D-35 Veterans on the move: "Остаётся, ночи в расчёте считаются (Recommended)". A moved veteran
  keeps the status; nights served in a squad count toward the 3 (B8).
- D-36 All modes in one run: "Да, если хватит реликвий (Recommended)". A player may own all three
  buyer modes in one playthrough; relics and the three wings (each imprinted once) are the limit
  (D2).
- D-37 Nodens' night-gaunts: "Переманивание + союзники (Recommended)". On nights the horn is lit, a
  share of the wave's night-gaunts switches sides; Nodens' top favour adds 2-3 allied night-gaunts
  every night, in any mode, with no crew (C4).
- D-38 Doom: "Ступени с объявлением (Recommended)". Every ~$150 of relics sold raises doom one step
  (at most 5); each step adds one extra enemy group to later nights and is announced ("море
  беспокоится"); doom also feeds the ending (C6, E4).
- D-39 Rivalry: "Без соперничества (Recommended)". Selling to one buyer costs nothing with the
  others; scarcity of relics is the limit (C5).
- D-40 Relic uses: "По одному в день (Recommended)". Sale from day 3, one-shot ammo from day 4,
  bait from day 5, each taught by the buyer who arrives that day; the order is random (D-26), so
  which buyer teaches which use varies by run (C7).
- D-41 The cult's hunt for the professor: "Новый враг-похититель". Not waves bending toward his
  room: a new **kidnapper** enemy (a cult abductor) appears in waves; if it reaches the lighthouse
  it wounds the professor. What a wound does and how often kidnappers come are OPEN (E6). Needs new
  enemy art. The professor's sleeping room no longer has a role (B4) (E2).
- D-42 Reveal: "За 3 улики, не позже 12-го дня (Recommended)". The letter writer is unmasked when
  the assistant has found 3 clues, at the latest on day 12; the reveal teaches Darkness (E1, D-22).
- D-43 Endings: "3 выбора × 2 версии (Recommended)". The professor tells the truth, gives a false
  ritual, or burns his notes; each in a better and a worse version set by doom (relics sold): up
  to 6 epilogues. All of them only delay the Old Ones, now confirmed by the owner (E4).
- D-44 The assistant's trip: "Плен, освобождение особой ночью (Recommended)". A trip can end in
  capture; holding a special night frees him; he is never lost for good (E3).
- D-45 Crew moves, the owner's own idea: "я вот подумал - а можно ж сделать менеджемент людей в
  башнях, чтобы если мы знаем о волне с моря - можно было бы снять людей с береговых башен и
  перевести на другую сторону? Роль людей и микроменеджемент ветеранов увеличивается". Then:
  "Бесплатно днём (Recommended)": by day people move freely between towers of their kind; and
  "Спит до возвращения людей (Recommended)": a tower with no crew keeps its hex and level but does
  not fire, a partly crewed tower (1 of 2) fires weaker. So the player may build more towers than
  people and keep some empty for the side the hints point to: gold buys towers, people are the
  real limit. Revives D-19's dormant tower. Towers with no crew are untouched: the Searchlight and
  the occult towers except the Summoning Circle, which has initiates (`data/crew.json`: riflemen,
  harpooners, sappers 2 each, gunners 3, initiates 2) (B8).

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
wave-0 relic and gives its beam mode (flare, lens or horn) as a story gift, and each buyer teaches
one relic use (sale, then one-shot ammo, then bait). Every later sale pays gold and favour; 3
relics to another buyer bring his mode, more favour brings people bonuses: more people
(smugglers), fewer crew per tower (scholar), crewless defenders (Nodens). Selling also raises doom
in announced steps, each adding an enemy group to later nights. At every dusk the player lights
any owned mode; keeping it is free, switching costs a little gold. Darkness joins once the letter
writer is unmasked. Wing rooms, from day 6, take the imprint of the mode lit that day for good and
open the towers that work with it, so the branch is which modes were lit on the days the wings
were built; every mode helps one enemy type, and every branch keeps an answer to flyers. Waves are
only partly known: each buyer hints at its own side (Nodens the sea, the smugglers the land, the
Yith both but often wrong, without saying which lines), and the Searchlight, the assistant's
rumours and signs on the board fill the gap. People are the real limit: by day they move freely
between towers, a tower left empty sleeps, so the player builds spare towers and mans the side the
hints point to; people who serve 3 nights become veterans, each making his tower hit 50 % harder
wherever he goes; squads try out a hex and can become towers. Meanwhile the assistant follows the
letters into town, at the risk of capture and a rescue night; 3 clues (or day 12 at the latest)
unmask the letter writer as the cult's leader, who sends kidnappers after the professor. The last
night is the cult's full assault; the professor tells the truth, gives a false ritual or burns
his notes, and doom picks the better or worse version: every ending only delays the Old Ones.

## 2. Story beat timeline

Recommended options applied where a beat depends on an OPEN part (marked "rec."). Waves follow the
LT-211 §5 curve (one new thing per night). Modes are lit each dusk for a switch price (D-32).

| day / night | beat | what unlocks |
|---|---|---|
| night 0 | comic: arrival, failed search, flight, keeper's call, the keeper shoots the creature | relic counter, first relic |
| day 1 | professor: "the cult grows stronger"; keeper: "we need people"; riflemen room cleared | rifleman tower; one tower affordable |
| nights 1-5 | **act 1**: plain beam until the gift; core rooms only (D-21); about 1 person per dawn (D-31) | squads of free people (D-29); crew moves by day (D-45) |
| night 1 | wave 1, very easy (land) | relic drops (no sale) |
| day 2 | first townsfolk arrive, as the arrival schedule shows (D-18) | arrival schedule visible; no hiring for gold |
| night 2 | wave 2, easy (sea front appears) | |
| day 3 | first buyer arrives, one of the three at random (D-26); takes the wave-0 relic and gives its beam mode (D-25); teaches the sale (D-40) | relic sale for gold + favour; doom steps (D-38); that buyer's hints on its side (D-27, D-34); gifted mode lit from this dusk (D-32) |
| day 4 | second buyer arrives (D-26), teaches one-shot ammo (D-40); assistant's first trip into town (a letter clue or a rumour, D-28; capture possible, D-44) | second buyer's favour and hints |
| day 5 | third buyer arrives (D-26), teaches bait (D-40) | third buyer's favour and hints |
| about days 5-8 | 3 relics to a second buyer (D-33) | that buyer's mode; daily choice between two modes |
| after night 5 | **save point 1** (save and title card only) | wing rooms open (D-21), each imprinted by the mode lit on its build day |
| nights 6-10 | **act 2**; about 2 people per dawn; flyers from night 9; letter clues pile up; first veterans, moved to the side the hints name | favour tier 2 (6 relics): first people bonus |
| day 7-12 | reveal at the 3rd clue, day 12 at the latest (D-42): the letters were bait, the writer leads the cult | Darkness learned, lit from that dusk (D-22, D-32); kidnappers start (rec., E6) |
| after nights 10 and 15 | **save points 2 and 3** (saves only) | |
| days 11-19 | **acts 3-4**: today's waves 1-10 (LT-211 §5); about 3 people per dawn in act 4; late visitors; rescue night if the assistant was captured (D-44) | favour tier 3 (10 relics), Nodens' allied night-gaunts (D-37); remaining wings |
| night 20 | finale: the cult's full assault, then the professor's choice | one of up to 6 epilogues (D-43) |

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

DECIDED: D-5, D-7, D-18, D-19 (revived by D-45), D-20, D-29, D-30, D-31, D-35, D-45; LT-211 §4 (no
wage; no losses; free people stand as temporary night posts) where D-18 does not replace it.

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

### B6 DECIDED: what a veteran does (D-20, D-30, D-35)

- A person who serves **3 nights on the same tower** becomes a veteran (3 is the lab's starting
  number). Nights served in a squad on one hex count too and carry over if the squad evolves (B7);
  confirmed by D-35.
- **Each veteran in a tower's crew adds +50 % damage**: a 2-crew tower with two veterans deals
  +100 %.
- **The status belongs to the person** (D-35): a moved veteran keeps it on any tower of his kind
  and adds +50 % from his first night there; only a newcomer's count toward the 3 nights restarts
  on a move. Moves are free by day (D-45, B8).
- **Interplay with the scholar's bonus** (tier 2: upgraded towers need 1 fewer crew, D-18): a
  2-crew tower can then run on 1 veteran (+50 %) at full rate and free a person, or keep 2
  veterans (+100 %). A tower's normal crew is its maximum; the scholar's bonus lowers what counts
  as fully manned, so on an upgraded tower 1 of 2 is no longer the weaker "partly crewed" state of
  D-45. The owner's example ("оставить 2х ветеранов в башне") fits it.
- Not taken: a veteran counting as 2 crew (round C, H7 patch), a veteran crewing a second kind of
  tower; wounds and named people (rest of H7), since people are not lost (B3); losing the status
  or a settling-in night on a move (B8's other options).
- Risk: +50 % per veteran snowballs the earliest towers far more than the +10 % that revision 2
  flagged, and free moves let a few veterans follow tonight's threat every day. The lab tests ×2
  and ÷2 of the bonus and of the 3 nights next to the baseline (local rule: double or halve
  first), and checks the scholar's crew bonuses plus veterans do not make the late game trivial.

### B7 DECIDED: squads that can be recalled or evolved into a tower (D-29)

The owner's idea, built on today's **reserve posts** (`data/crew.json` `post`: 2 crew, a weak
rifle, gone at dawn). **A squad is a cheap seed**: free people of one kind are placed as a squad on
a hex (no gold); it fights at night like a post and stays where it is. By day the player recalls it
for free (the people go back to the reserve) or pays the tower's gold price to **evolve** it into
that kind's tower on the same hex (riflemen -> Rifleman, harpooners -> Harpooner, sappers ->
Dynamite crew, initiates -> Summoning Circle). A squad can evolve only into a tower its rooms have
opened, so wings and imprints still decide which towers exist (D-17). Veterans in the squad carry
over as veterans of the new tower, each adding +50 % damage from its first night (B6). For the
player: try a position for a night at no cost, then commit gold where it worked. Since D-45
squads, towers and the reserve are one pool by day: people move freely between them. The
difference: a squad costs no gold and leaves nothing behind when recalled, while an empty tower
keeps its hex, level and gold value and only sleeps until people return.

Not taken: every tower starting as a squad; only veteran squads evolving. Risk: a free fighting
squad on every hex can replace towers; the lab keeps squad damage at today's post level, checks
squads do not hold night 9 alone (a rifle squad hits flyers weakly, so the anti-air rule D-13 is
unchanged), and checks that squads do not farm veterans for free (veteran squads standing in
safe spots, then evolving).

### B8 DECIDED: moving people between towers (D-35, D-45)

The owner's idea: knowing a wave comes from the sea, take people off the land towers and put them
on the coast ("Роль людей и микроменеджемент ветеранов увеличивается").

- **Moves are free by day** ("Бесплатно днём (Recommended)"): people move between towers of their
  kind (riflemen to Rifleman towers, harpooners to Harpooner towers, and so on), and between
  towers, squads and the reserve. No moves at night.
- **An empty tower sleeps** ("Спит до возвращения людей (Recommended)"): it keeps its hex and
  level but does not fire until people return. A **partly crewed** tower (1 of 2, or 1-2 of a
  Coast battery's 3) fires weaker; the example is damage in proportion to the crew present, the lab
  sets the curve. The scholar's tier-2 bonus lowers the crew that counts as full (B6).
- **Veterans keep their status** on a move and nights in a squad count (D-35, B6).
- **Unaffected**: towers without crew (the Searchlight; Elder Sign, Necronomicon, Resonator, Silver
  Key Gate). The Summoning Circle has initiates and does take part.
- **Consequence**: a player may own more towers than people and keep some empty for the side the
  hints point to (D-27, D-34). Gold buys towers; people are the real limit. Crew moves are the
  cheap daily answer to a side hint, the paid mode switch (D-32) the dearer one.
- This revives D-19's dormant tower: it was dropped because a tower could not lose its crew.

Not taken: a gold or a night's cost per move; an empty tower that fires weakly or decays. Risks:
daily reshuffling becomes a chore, so the day screen needs fast moves (drag a person, or "man the
sea side" in one action); empty towers on every hex make gold matter less, so whether a tower may
be built empty, and any limit on spare towers, is OPEN (B9); the lab checks that a player who
never moves anyone is not far behind.

### B3 OPEN: can people be lost

1. **No losses** (LT-211), except story events (the assistant captured, D-44). A tower stands
   empty only by the player's choice (D-45), never by a death.
2. **Losses when the lighthouse is hit**: each creature that reaches the lighthouse kills one man
   of the reserve; people become a second life bar (run 1 C1).
3. **Losses only on story nights** (the reveal, the finale).

Recommended: **1**. Keeps LT-211; the doom counter and the cult's hunt already add pressure. Risk:
no emotional weight on people.

### B9 OPEN: building towers ahead of crew

D-45 lets towers stand empty. Can a tower be **built** empty, and is there a limit?

1. **Built empty is allowed, no limit**: the player buys a tower with gold alone and mans it later
   (the same result as building it manned and moving the crew off, with fewer clicks). Gold
   decides how many spare towers exist.
2. **Built only with its crew**, emptied later by a move: a tower is always seen manned once, and
   spares need a person passing through.
3. **Built empty allowed, but at most one empty tower per two manned**: spares exist, but the
   board cannot fill with sleeping towers.

Recommended: **1**. Simplest and matches the owner's "people are the real limit". Risk: a rich
player builds sleeping towers on every hex and only moves people; the lab checks gold still
competes between towers, rooms, upgrades and mode switches, and option 3 is the fallback.

### B4 OPEN: the professor's day action

The assistant's trip into town is decided (D-9). Picking the professor's sleeping room was the
recommended answer only because waves were to bend toward it; D-41 replaced that with a kidnapper
enemy, so the room no longer matters.

1. **No day action**: the professor is a story figure (scenes, the final choice). A wound (E6) then
   cannot cost him a day action and needs another penalty.
2. **Hypotheses (C12/H5)**: each day he offers 2 theories from the relics collected ("Deep Ones
   fear fire"); the chosen one gives a counter bonus while it is tested. A wound makes him skip a
   day.
3. **Letters** (run 2 C5/H8: each letter brings a group 2 days later).

Recommended: **1** for v1. The days already hold the sale, the mode switch, crew moves and the
assistant's trip. Risk: the professor is passive in play; option 2 is the strongest later addition
and gives the kidnapper's wound a clear cost.

## 5. (c) Buyers and the relic economy

DECIDED: D-4, D-6, D-8, D-12, D-14, D-18, D-25, D-26, D-27, D-33, D-34, D-37 to D-40.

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
sit at 6 and 10 relics. The other two buyers give their mode at 3 relics (D-33, C8). On top of
the table, **every buyer hints at its own side of the coming waves** from its first sale, more
accurately as favour grows (D-27, D-34). Which bonus sits at tier 2 and which at tier 3 is a draft;
the lab may swap them. Dropped from revision 1: the scholar's
room blueprints and letter clues, the smugglers' recruits of roomless kinds and cheaper mundane
rooms (replaced by the modes and the people bonuses). Risk: gold is the same everywhere, so the
choice is about the tiers; the lab checks that no buyer is always best.

### C4 DECIDED: Nodens' night-gaunts (D-37)

**Horn share plus allies.** On nights the horn is lit (D-32), a share of the wave's night-gaunts
switches sides (example 1 in 3, growing with favour); Nodens' tier 3 adds 2-3 allied night-gaunts
every night, in any mode, with no crew (they reuse `SimAlly`). Night-gaunts keep spawning, so
flyers stay a threat for the other branches' balance. Not taken: top favour stopping night-gaunts
altogether (it would void the anti-air rule D-13 for Nodens players); the horn share only. Risk:
the lab checks the allies do not make the late game trivial.

### C5 DECIDED: no rivalry between buyers (D-39)

Any relic can go to any buyer and selling to one costs nothing with the others; there are too few
relics to fill all three, so focus is the choice. Since D-27 spreading sales also buys hints on
more sides, so focus and spread both have a price. Not taken: selling to one lowering the other
two (H3); a pledge to one patron on day 5. Risk: a player who spreads evenly reaches no top reward;
the UI must show the thresholds.

### C6 DECIDED: the doom counter (D-38)

**Steps with an announcement.** Every ~$150 of relics sold raises doom one step, at most 5; each
step adds one extra enemy group to the following nights and is announced ("море беспокоится").
Doom also picks the better or worse version of the ending (D-43, E4). Not taken: a small % of
enemy HP per sale; doom affecting the ending only. Risk: too soft makes selling always right, too
hard always wrong; the lab sets the step and the group size. Open detail for the lab: which side
the extra group comes on, and whether buyer hints show it.

### C7 DECIDED: one relic use a day (D-40)

**Sale from day 3, one-shot ammo from day 4, bait from day 5**, each taught by whichever buyer
arrives that day. The arrival order is random (D-26), so which buyer teaches which use varies by
run, and each teaching line is written three times (once per buyer). Matches the "one new thing per
night" curve. Not taken: all three uses on day 3; ammo from night 1. Risk: relics pile up unused on
nights 1-2, which is what the outline describes anyway.

### C8 DECIDED: favour threshold for the other two modes (D-33)

**3 relics.** The two buyers who did not give the story gift (D-25) each give their mode at 3
relics sold to them, so a second mode often arrives in act 1 or early act 2, and since D-32 it
gives a daily choice at once. Not taken: 5 relics; a rising price (3 for the second mode, 6 for the
third). Risk: with the gift plus two cheap modes most players own all three by act 3 (allowed,
D-36); the lab counts modes owned per act across seeds, and the rising price is the fallback.

## 6. (d) Branching after day 3-4

DECIDED: D-7 (different room branches after day 3-4), D-13 (anti-air in every branch), D-14 (beam
modes), D-15 (Darkness, drawbacks; its 5-night lock superseded by D-32), D-16 (hidden wave),
D-17 (imprinted wings), D-21 to D-25, D-27, D-28, D-32 to D-34, D-36 (answers below).

### D1 DECIDED: what a branch is (D-14, D-15, D-17, D-32)

- **Beam modes.** Flare (smugglers), lens (scholar), horn (Nodens), each the buyer's tier-1
  reward (the first buyer to arrive gives it as a story gift, D-25), plus Darkness from the reveal
  (D-22). Act 1 runs on today's plain beam until the story gift. At each dusk the player lights
  one owned mode; keeping it is free, a switch costs gold (D-32, D11).
- **Rooms.** Core rooms, gold only and the same in every branch: Keeper's quarters (Rifleman,
  riflemen), Boathouse (Harpooner, harpooners), Lamp shed (Searchlight), Shooting range (Rifleman
  L3 b Gangsters). Three wing rooms take the imprint of the mode lit when they are built: **Powder
  store** (folds in Powder store, Watch gallery, Gun yard), **Library** (Library, Tillinghast's
  laboratory, Observatory), **Ritual chamber** (Sigil room, Shrine, Ritual chamber; the Shrine's
  night luck becomes part of it in every imprint). Each wing is built once; an imprint opens a
  tower pair (D5). The buyer who granted the lit mode sells that imprint cheaper.
- **The branch** is therefore which modes were lit on the days the wings were built: a player who
  builds the Powder store on a flare day and the Library on a lens day gets a mixed set. Example:
  all three wings under one mode gives that mode's full set. Since the mode can change daily, the
  player may switch for one day only to imprint a wing; the switch price (D-32) is then the
  imprint's extra price.
- Not taken in round 2 (owner's list): fewer floors per branch (run 3 H4), leased rooms repossessed
  on betrayal (run 3 H7), refugee columns; the buyers-gate-story-rooms scheme of revision 1.

### D2 DECIDED: one campaign can own every mode (D-36)

**Nothing locked; relics limit it.** One mode is a gift (D-25), the other two cost 3 relics each
(D-33), so a player may own all three buyer modes plus Darkness. With daily switching (D-32) the
limits are the switch price, the three wings (each imprinted once) and relics: tiers 2-3 of all
three buyers stay out of reach (about one and a half buyers' full rewards). Not taken: at most two
modes per campaign; exactly one mode by a pledge. Risk: a strong player mixes everything;
acceptable.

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
- Darkness is learned only at the reveal (D-22, D-42: day 7 to day 12), so its column is used only
  for wings built after it.
- The lab checks each set against the night-9 wave (3 night-gaunts) and later flyer waves, and
  rearranges cells if one set loses more than 3 of 20 seeds above the others.

### D6 DECIDED: wing rooms before the first mode is lit (D-21)

**Wings open only from save point 1** (night 6), when a mode is lit; act 1 is core rooms only; an
imprint is fixed for good. Every player has a mode by then (the story gift, D-25). Act 1 has only
3 towers (Rifleman, Harpooner, Searchlight); LT-211 §5 targets a rifleman-only bot losing 0 of 20
before wave 10, so nights 1-5 are safe. Not taken: wings under the plain beam with a weak neutral
imprint re-imprinted once later; re-imprinting any wing for gold at any time.

### D7 DECIDED: who grants Darkness, and when (D-22, D-42)

**Learned at the letter writer's reveal** (D-42: the assistant's 3rd clue, day 12 at the latest),
as the cult's secret: an occult option for the second half. Since D-32 it is lit at any dusk from
the reveal on, like any owned mode, for the same switch price; before the reveal only buyer modes
and the plain beam can be lit. Not taken: free for everyone from save point 1; a buyer's reward.
Risk: the lab must still check Darkness is not always best for an occult build (round A, C29 kill
rule).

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

What a hint shows at each favour level and how the Yith's errors look are set in D12 (D-34). A
player who courts one buyer sees one side well; the Yith trades accuracy for coverage.

**Scouting open to everyone** (D-28):

- **The Searchlight** (core room, every branch): a lit Searchlight shows the next group on its side
  before it arrives.
- **The assistant's rumour**: his day trip can bring a rumour about the next night instead of a
  letter clue, a choice between story (E1) and tactics.
- **Signs on the board**: sea foam, birds, fog and the like hint at the composition without
  numbers.

Not taken: one buyer giving all the extra hints (revision 2's draft), spending a relic for a
revelation. Risk: the Searchlight becomes a must-build; the lab checks a player without it is not
blind. Hints pay off through two reactions: free crew moves by day (D-45) and the paid daily mode
switch (D-32).

### D11 DECIDED: when and how a mode is lit or switched (D-32)

Reopened in round 4 ("Давай правила включение режима обсудим отдельно с большими вариантами"),
answered in round 5: "4. Каждый вечер за плату (Recommended)". Replaces D-15's 5-night lock.

- **At each dusk the player lights any owned mode** (flare, lens, horn, or Darkness after the
  reveal); keeping yesterday's is free, a switch costs gold (example $40, the lab tunes it). This
  is the owner's first wish ("одну волна - один режим, другую - другой") with a price.
- **Save points** (after nights 5, 10, 15) are only act ends, title cards and saves.
- **Story gift**: the gifted mode can be lit from the dusk after the gift scene (day 3), which
  settles revision 2's question of a mode earned mid-act: any mode can be lit from the dusk after
  it is earned.
- **Wings**: a wing takes the imprint of the mode lit for the night of its build day (D-17, D-21).
  A one-day switch can buy an imprint, so the switch price is also an imprint price.
- **Hints**: daily and per side (D-27, D-34), so tonight's mode is read from tonight's hints and
  signs; the drawbacks (D-24) pull against the hints every night.

Not taken (round A variants): the lock per act, a tide calendar, a calendar default with a paid
override, a per-night fuel cost, a mid-night swap, a two-faced lamp with a mode per side (the
strongest later addition if wanted). Risk: the "plan for an act" feel is lost, and the lab must
show switching is a decision (round A, C16 experiment: a bot that picks once per 5 nights against
one that picks nightly; kill if the lock costs no losses, or the nightly bot switches every night).
Price details are OPEN (D13).

### D12 DECIDED: what a buyer's hint shows (D-34)

"Точнее с расположением, ошибки Йита скрыты (Recommended)". Detail grows with favour:

- **First sale**: tonight's enemy kinds on that buyer's side.
- **More favour** (tiers 1-2): counts and order.
- **Top tier**: tomorrow's night as well.
- **The Yith** gives the same lines for both sides, each wrong with a chance that falls with
  favour (example about 50 % at the first sale, 30 % at tier 2, about 15 % at the top tier); wrong
  lines look exactly like right ones.
- Flyers count on the side they come from.

Not taken: hints about the next act given at the save point; the Yith marking his confidence. Risk:
flyers' side must be readable, or night-gaunts fall between Nodens and the smugglers; if flyers
mostly come from the sea, Nodens covers air too, and the lab checks that is not too strong.

### D13 OPEN: the switch price in detail

D-32 sets a gold price per switch (example $40). Not yet set:

1. **One flat price for every switch**, to any mode, Darkness or back to the plain beam; the first
   lighting of a newly earned mode is free (the gift, a bought mode, Darkness at the reveal).
   Easy to read; a new mode is tried at once.
2. **One flat price, no free first lighting**: simplest rule; a new mode costs a switch like any
   other.
3. **A price that rises with each switch in the same act** (for example $20, $40, $80) and resets at
   the save point: occasional switches are cheap, nightly flips are dear, so an act keeps some of
   the lock's shape.

Recommended: **1**. Simplest to show and rewards earning a mode. Risk: if the flat price is too low,
players switch every night and the imprint price is trivial; option 3 is the fallback if the lab's
nightly bot switches every night.

## 7. (e) The letter writer and the endings

DECIDED: D-9, D-41 to D-44.

### E1 DECIDED: when the writer is revealed (D-42)

**Clue-driven with a latest day**: the assistant's trips gather letter clues; the 3rd clue
unmasks the writer as the cult's leader (as soon as day 7), otherwise the reveal comes on day 12.
The reveal teaches Darkness (D-22), lit from that dusk (D-32). Each trip spent on a rumour (D-28)
or lost to capture (D-44) delays it. Not taken: a fixed day 10; the finale only. Risk: an early
reveal changes the second half's text; two variants to write.

### E2 DECIDED: how the cult hunts the professor (D-41)

**A new kidnapper enemy** ("Новый враг-похититель"), not waves bending toward his room: a cult
abductor appears in some waves and heads for the lighthouse; if it reaches it, the professor is
wounded. The professor's sleeping room plays no part any more (B4). Not taken: front weight by the
room he sleeps in; bending only on story nights. What a wound does and how often kidnappers come
are OPEN (E6). Cost: **new enemy art** (a brushwork sprite; the art-studio sketch route is the
owner's way for new enemies) and a new enemy in `data/enemies.json`.

### E3 DECIDED: the risk of the assistant's trip (D-44)

**Captured, then a rescue night**: a trip can fail (example 1 in 4); the assistant is held and no
trips happen until a special night is held to dawn, which frees him; he is never lost for good.
Not taken: wounded for 2 days; lost for good. Risk: the rescue night is new content (its own wave
and text).

### E4 DECIDED: endings (D-43)

**3 final choices x 2 versions by doom = up to 6 short epilogues.** The professor tells the truth
(the cult gets the ritual, the light holds this time), gives a false ritual (the cult is broken,
the professor marked), or burns his notes (the cult loses its prize, the town is lost). Doom
(relics sold, D-38) picks the better or worse version: how much survives. Every ending only delays
the Old Ones, never defeats them; owner-confirmed with this answer. Not taken: one ending per
dominant buyer; one fixed ending. Risk: 6 epilogues to write (2-4 panels each).

### E6 OPEN: the kidnapper's wound and how often it comes

D-41 adds the kidnapper. Two things are not set:

What a wound does:

1. **Lighthouse HP plus a mark on the ending**: a kidnapper that gets through costs lighthouse HP
   like any creature (more, for example 3) and counts as a wound; wounds weigh the ending with doom
   (D-43). Works whatever the professor's day action is (B4).
2. **The professor misses his next day action**: needs B4 to give him one (B4 option 2).
3. **Three wounds and the professor is taken**: a rescue night like the assistant's (D-44); losing
   it ends the campaign or forces the worst ending.

How often kidnappers come:

1. **From the reveal on** (D-42, day 7-12), 1-2 kidnappers on about every second night, more with
   doom; none before the cult shows its hand.
2. **From night 1**, rare, the threat explained only at the reveal.
3. **Only on story nights** (the reveal night, the rescue night, the finale).

Recommended: **wound 1, frequency 1**. Uses existing systems (lighthouse HP, the ending's doom
weight) and ties the hunt to the reveal. Risk: a kidnapper must read as different from other
cultists at game size (art), and its side matters for the hints: if it comes from the town, the
smugglers' hints show it; the lab checks one kidnapper per night does not make the land side the
only one worth manning.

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
favour, doom); an act ends in a title card and a save point. Since D-32 the beam mode is picked
each dusk, not at the save point (D11). Uses LT-211's 20 waves as they are. A run of 2-3 hours
needs saving, which the game does not have yet. Not taken: separate chapters with partial
carryover, short chapters cut from the 20 waves.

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
| One beam that helps mundane towers | beam modes (flare, lens, horn; the first a story gift, the others at 3 relics) and Darkness (from the reveal), picked each dusk, a switch costs gold | DECIDED D-14, D-15, D-22, D-25, D-32, D-33; price details D13 |
| Arrivals at dawn, +1 per people room up to beds | fixed base stream growing 1 -> 2 -> 3 a dawn on a visible arrival schedule; smugglers add rows | DECIDED D-18, D-31 |
| Hiring for gold while the room stands | no hiring for gold | DECIDED D-18 |
| One person = one crew, crew per tower fixed, a tower always manned | veterans (+50 % damage each, kept on a move); people move freely between towers by day; empty towers sleep, partly crewed ones fire weaker; scholar's crew bonuses; Nodens' crewless defenders | DECIDED D-18, D-30, D-35, D-45; building empty B9 |
| Free people stand as night posts, gone at dawn | squads that stay and can be recalled or evolved into towers | DECIDED D-29 |
| Wave composition known before dusk | waves partly hidden; buyer hints by side, Searchlight, rumours, signs | DECIDED D-16, D-27, D-28, D-34 |
| Relics: sale only | sale, one-shot ammo, bait; sales raise doom in steps that add enemy groups | DECIDED D-8, D-38, D-40 |
| Enemy roster | a new kidnapper enemy hunting the professor | DECIDED D-41; wound and frequency E6 |
| No losses | assistant capture and a rescue night | DECIDED D-44 |

## 10. Questions for the owner

Most blocking first. Each line: the question in plain words, the options, the recommendation
first.

- Q1. The cult's kidnapper (a new enemy that wounds the professor if it reaches the lighthouse):
  what a wound does: costs lighthouse HP and counts against the ending (rec.) / the professor
  misses his next day action / three wounds and he is taken, with a rescue night; and how often it
  comes: from the reveal on, 1-2 on about every second night, more as doom grows (rec.) / from
  night 1, rarely / only on story nights. Needs new enemy art.
- Q2. The price of switching the beam mode at dusk: one flat price for every switch, the first
  lighting of a newly earned mode free (rec.) / one flat price, no free first lighting / a price
  that doubles with each switch in the same act and resets at the save point.
- Q3. Building towers ahead of people (empty towers sleep): a tower may be bought empty with gold
  and manned later, no limit (rec.) / a tower is always built with its crew and can be emptied
  later / empty towers allowed, but at most one per two manned towers.
- Q4. The professor's own daily action, now that his sleeping room no longer matters: none, he is
  a story figure (rec.) / picking a theory each day that gives a bonus against one enemy / writing
  letters for help.
- Q5. Day 1 money: just enough for one rifle tower, $90 (rec.) / today's $300 but nothing else
  on sale on day 1 / $150.
- Q6. Who mans the first tower on day 1: the professor and the assistant (rec.) / two riflemen
  who fled with them / the keeper and the assistant.
- Q7. The riflemen room: the keeper's own quarters, shown being cleared (rec.) / a separate free
  barracks / a cheap room the player builds on day 1.
- Q8. Wave 0: comic panels, then the last seconds on the game board with the relic flying into
  the counter (rec.) / comic only / a scene played entirely on the board.
- Q9. What the Yith buyer looks like: a Miskatonic scholar whose mind the Yith took over (rec.) /
  the Yith themselves through a time window / the Mi-Go, fungi from beyond who study relics.
- Q10. Who the letter writer is: a member of the Marsh family, who brought the cult to Innsmouth
  (rec.) / a new character such as the harbour master / a townsman the player already met on
  day 2.
- Q11. Later visitors: a few fixed story days plus visitors triggered by what the player did
  (rec.) / all on fixed days / all triggered.
- Q12. Can people die: no, only the assistant's capture as a story event (rec.) / each creature
  that reaches the lighthouse kills one / only on story nights.
- Q13. Losing the lighthouse: retry from the last dawn (rec.) / from the start of the 5-night act
  / the story goes on with a loss.
- Q14. Does Skirmish get the story's new rules (buyers, beam modes, wings, crew moves): no (rec.) /
  relic uses and doom only / everything.
