# LT-212: Story mode (draft)

Status: **draft, revision 5** (2026-12-27). Docs only, no implementation tasks yet. Every part is
marked **DECIDED** (the owner said it; quoted) or **OPEN** (options with a recommendation).
Revision 2 folded in the owner's answers of rounds 1-2 (campaign shape, Skirmish, buyer pay, beam
modes, imprinted wings, people); revision 3 folded in rounds 3-4 (wing timing, Darkness, imprint
table, drawbacks, the story first mode, buyer arrivals, wave hints and scouting, squads, veterans,
people stream) and reopened the mode-switching rules; revision 4 folds in rounds 5-7 (a mode
lit each dusk for a price, replacing the 5-night lock; the other modes' price; hint detail;
veterans on the move; Nodens' night-gaunts; doom; buyer rivalry; relic uses; the cult's
kidnapper; the reveal; endings; the assistant's capture) and the owner's crew-moves idea (people
moved between towers by day, towers left empty sleep). Revision 5 folds in rounds 8-10: the
opening (gold, the first crew, the riflemen room, wave 0), the kidnapper, the switch price, two
model changes (a tower only from an outpost that stood one night; people in two classes, ordinary
and occultist, with occultists made in occult rooms), sanity, deaths, losing, the Yith and a new
ending, the letter writer, later visitors, the professor, and Skirmish taking the story's
mechanics.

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
- Crew today (`data/crew.json`): riflemen, harpooners, sappers 2 per tower, gunners 3, the
  Summoning Circle's initiates 2; the Searchlight and the other occult towers have none. A
  reserve post is 2 crew with a weak rifle (damage 6, interval 0.8), gone at dawn. Towers are
  `kind: mundane` (Rifleman, Harpooner, Dynamite crew, Coast battery, Searchlight) or `kind:
  occult` (Elder Sign, Necronomicon Reader, Tillinghast Resonator, Silver Key Gate, Summoning
  Circle) in `data/towers.json`; occult towers hold a sanity reserve.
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
  relic counter. Form set by D-49 (comic, then the board).
- D-3 Day 1: the professor says the cult is gaining strength; the keeper says three people are not
  enough; the first room for riflemen is cleared as a story beat; the player can build **one
  tower** ("есть 2 людей + начальный запас денег"). **Changed by D-46, D-47, D-48, D-52**: the
  room is the Keeper's quarters; the professor and the assistant stand as one **post** on day 1
  (towers come only from posts), which becomes the first tower on day 2; gold is $300, people are
  the limit.
- D-4 Night 1 "очень простая", relics collected but **not sold** ("пока реликвии не продаются еще,
  ибо некому").
- D-5 Day 2: the first townsfolk come to the riflemen room, so night 2 has more to build with.
  Night 2 "тоже простая". The letter writer is among them (D-60).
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
  (D-39) and when bait and ammo arrive (D-40). **Round 10 (D-59)**: the Yith buyer is the Yith
  itself through a time window, not a possessed scholar; "the scholar" below means the Yith.
- D-9 "Автор писем — глава культа": the letters were bait; the cult needs the professor. Night
  waves bend toward the room he sleeps in. By day the assistant can go into town after a letter
  clue, at a risk. The final choice is what the professor reveals; the ending is computed from the
  choices accumulated over the campaign. Round 7 changed how the hunt plays: a new kidnapper enemy
  instead of waves bending toward his room (D-41), so his sleeping room no longer matters; and set
  the reveal (D-42), the endings (D-43) and the trip's risk (D-44). Round 8-10: the wound and
  frequency (D-50), the writer is a townsman met on day 2 (D-60), a Yith ending (D-59).

DECIDED in round 1 (owner's form answers, labels verbatim):

- D-10 Campaign shape: "Одна история, 20 ночей (Recommended)". One 20-night campaign in 4 acts of
  5 nights; an act ends in a title card and a save point; everything persists (rooms, people,
  relics, gold, favour, doom). Uses LT-211's 20 waves.
- D-11 Today's single run: "Оставить как «Схватку» (Recommended)". It stays as a separate
  **Skirmish** mode, open from the start, on LT-211 rules (money only, all rooms by gold, relics
  sold from day 1). It remains the balance lab's control arm. **Rules changed by D-63**: the mode
  stays, but it takes the story's mechanics simplified to money (G2, G3).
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
  (D-13). This replaces the LT-211 room tree in story mode; ~~Skirmish keeps LT-211 (D-11)~~
  **reversed by D-63** (Skirmish takes the rooms for gold, G3). Since D-54 the Powder store opens
  mundane towers, the Library and the Ritual chamber occult ones (and initiate occultists, D-55).
- D-18 People: "Кол-во / эффективность / без людей (Recommended), Расписание прибытия" (round C,
  H3 and C9/H2). In story mode people **cannot be bought for gold** (the owner's round-2 message:
  people "приходили фиксированным числом в маяк, но один из торговцев( например контрабандист )
  позволял бы привлекать больше людей по своим каналам"). A fixed base stream arrives; a visible
  **arrival schedule** shows who comes in the next nights, and buyers can change it. Favour tier 1
  is the mode (D-14), so the people bonuses sit at tiers 2-3: the smugglers add people (extra rows
  on the schedule); the scholar's lore lets upgraded towers run with one fewer crew and lets one
  crew man two adjacent towers; Nodens gives crewless defenders (night-gaunt allies, sea
  sentinels). **Since D-54** people are of two classes, not kinds: the smugglers' rows bring
  ordinary people, the scholar's (the Yith's) crew bonuses apply to both classes (C3).
- D-19 Dropped: a "dormant tower" safety net for towers left without crew. The owner asked: "А как
  может башня остаться без людей? мы ж строим с людьми?" Answer recorded: a tower is built from
  people already in the reserve, so it cannot be left unmanned unless people can be lost (B3:
  no, D-57). Not needed. **Revived by D-45**: it was dropped only because a tower could not
  lose its crew; since the owner's crew-moves idea the player can take people off a tower by day,
  and the answer "Спит до возвращения людей (Recommended)" makes the empty tower sleep (no safety
  net needed, it is the player's own choice). Since D-52 a tower is never **built** empty: it comes
  from a post and is emptied only by a move.
- D-20 Veterans: "Ветераны мне нравятся" (round C, C14/H7). A person who serves several nights on
  a tower becomes a veteran. The effect is set in D-30. A related owner idea, squads of people that
  can be recalled or evolved into a tower by day ("Еще надо подумать про идею когда ты строишь
  расчет людей а днем его можно убрать, или эволюционировать в башню"), is set in D-29, now
  superseded by D-52 (outposts).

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
- D-29 Squads: ~~"Дешёвое семя (Recommended)"~~ **superseded by D-52**: the post is now the
  only way to a tower, not an optional seed. Revision 4 text: free people placed as a squad on a
  hex fight at night and stay; by day the player recalls them for free or pays the tower's price to turn the squad
  into that kind's tower on that hex (B7).
- D-30 Veterans, the owner's own design: "Башня бьет сильнее процентов на 50 за каждого ветерана в
  ней. Возникает интересный баланс - после бонуса ученого можно оставить 2х ветеранов в башне чтобы
  увеличить урон а можем снять одного ветерана и перевести на другую башню". A tower deals +50 %
  damage per veteran in its crew; a person becomes a veteran after 3 nights on one tower (a
  starting number for the lab). People can be moved between towers by day (implied by the owner's
  example; the transfer rule is set in D-35 and D-45) (B6). Across tower kinds: OPEN (B10).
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
  details set by D-51 (one price, the first lighting free) (D11).
- D-33 Price of the other two modes: "3 реликвии (Recommended)". The two buyers who did not give
  the story gift each give their mode at 3 relics sold to them (C8).
- D-34 Hint content: "Точнее с расположением, ошибки Йита скрыты (Recommended)". First sale:
  tonight's enemy kinds on that buyer's side; more favour: counts and order; top tier: tomorrow
  night too. The Yith's wrong lines look exactly like right ones (example: about 50 % wrong at the
  first sale, falling to about 15 % at the top tier) (D12).
- D-35 Veterans on the move: "Остаётся, ночи в расчёте считаются (Recommended)". A moved veteran
  keeps the status; nights served in a squad (since D-52, a post) count toward the 3 (B8).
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
  it wounds the professor. What a wound does and how often kidnappers come: D-50. Needs new
  enemy art. The professor's sleeping room no longer has a role (B4) (E2).
- D-42 Reveal: "За 3 улики, не позже 12-го дня (Recommended)". The letter writer is unmasked when
  the assistant has found 3 clues, at the latest on day 12; the reveal teaches Darkness (E1, D-22).
- D-43 Endings: "3 выбора × 2 версии (Recommended)". The professor tells the truth, gives a false
  ritual, or burns his notes; each in a better and a worse version set by doom (relics sold): up
  to 6 epilogues. All of them only delay the Old Ones, now confirmed by the owner (E4). D-59 adds
  the Yith ending; wounds (D-50) weigh the version with doom.
- D-44 The assistant's trip: "Плен, освобождение особой ночью (Recommended)". A trip can end in
  capture; holding a special night frees him; he is never lost for good (E3).
- D-45 Crew moves, the owner's own idea: "я вот подумал - а можно ж сделать менеджемент людей в
  башнях, чтобы если мы знаем о волне с моря - можно было бы снять людей с береговых башен и
  перевести на другую сторону? Роль людей и микроменеджемент ветеранов увеличивается". Then:
  "Бесплатно днём (Recommended)": by day people move freely between towers of their kind (since
  D-54: of their class); and
  "Спит до возвращения людей (Recommended)": a tower with no crew keeps its hex and level but does
  not fire, a partly crewed tower (1 of 2) fires weaker. So the player may own more towers than
  people and keep some empty for the side the hints point to: gold buys towers, people are the
  real limit. Revives D-19's dormant tower. ~~Towers with no crew are untouched: the Searchlight
  and the occult towers except the Summoning Circle~~ **since D-53 and D-54 every tower has a
  crew** (sizes B13), and since D-52 each tower first stands a night as a post (B8).

DECIDED in rounds 8-10 (owner's form answers; labels and text verbatim):

- D-46 Day-1 money. The owner typed: "люди у нас не стоят денег получается, потому что сами
  приходят - бабло идет только на комнаты и строительство башен"; then "$300, как в обычной игре
  (Recommended)". People are free; gold goes to rooms, post upgrades into towers and mode
  switches. Story mode starts with $300; day 1 is limited by people (2 people, one post), not
  gold. Revision 4's recommended $90 is dropped (A4).
- D-47 Day-1 crew: "Профессор и помощник (Recommended)". The professor and the assistant stand as
  the first post on day 1, which becomes the first tower on day 2 (D-52). When they leave the crew
  is OPEN (A5).
- D-48 The riflemen room: "Это Покои смотрителя (Recommended)". The room cleared on day 1 is the
  built-in Keeper's quarters; it opens the Rifleman kind (A3).
- D-49 Wave 0: "Комикс, потом поле (Recommended)". Comic panels, then the last seconds on the board
  with the relic flying into the counter (A1).
- D-50 The kidnapper: "Урон маяку + минус к концовке, с раскрытия (Recommended)". A kidnapper that
  gets through costs lighthouse HP (more than a normal creature, example 3) and counts as a wound;
  wounds weigh the ending with doom. Kidnappers come from the reveal on, 1-2 on about every second
  night, more as doom grows. Needs new enemy art (E2).
- D-51 Switch price: "Одна цена, первое включение бесплатно (Recommended)". One flat price for
  every switch at dusk (to any owned mode, Darkness or the plain beam); the first lighting of a
  newly earned mode is free (D11).
- D-52 Outposts, the owner's own rule: "У нас теперь механика такая - сперва ставим пост людей,
  они отстреливаются 1 волну, на утро - там можно сделать апгрейд до башни. Так что просто строить
  башни нельзя - только через форпост". A tower is built only by upgrading a post (2 free people
  on a hex) that has fought one night, from the next morning, for the tower's gold price. No tower
  is bought outright or built empty. **Supersedes D-29** (squads as an optional seed) and settles
  revision 4's question on building towers ahead of crew (B7).
- D-53 Occult posts: "Через оккультный пост, и ему нужны оккультисты. Мне кажется не надо выводить
  их из башен - они должны руководить всей этой мистикой. Первые оккультные посты - тоже надо
  прописать сюжетно". Occult towers come from an occult post manned by occultists, who stay in
  the tower and run it. The first occult posts come from a story scene; which beat is OPEN (B11).
- D-54 Two classes of people: "Я думаю что у нас люди делятся только на 2 категории: обычные /
  оккультные. Специализация добавляется только комнатамми, предполагается что любой может
  переучится на гарпунщика или на динамитчика. Соответственно простые посты - могут расти в любую
  открытую башню, а оккультные - в любую открытую оккультнуюю". Ordinary and occultist only; a room
  opens a tower kind and any person of the class retrains for it; the per-kind crews (riflemen,
  harpooners, sappers, gunners, initiates) are no longer separate people in story mode. An
  ordinary post upgrades into any opened mundane tower, an occult post into any opened occult
  tower; crew moves stay within a class (B12, B8). Edges OPEN (B10, B13).
- D-55 Occultist source: "Из обычных, через оккультную комнату (Recommended)". An ordinary person
  is initiated into an occultist by day while an occult room (Library or Ritual chamber wing)
  stands; example one a day; one way (B12).
- D-56 Sanity: "Остаётся (Recommended)". Occult towers need occultists and still drain the shared
  sanity pool (B12).
- D-57 Deaths: "Нет, только плен помощника (Recommended)" (B3).
- D-58 Losing: "Повтор с последнего рассвета (Recommended)". Autosave each dawn; a fallen
  lighthouse replays from the last dawn (F2).
- D-59 The Yith: "Давай возьмем Йита из окна времени, но добавим сюжетный ход в том что в одном из
  финалов наш профессор может поменяться сознанием с Йитяниным. (а может и все спасенные люди,
  один из неплохих исходов - потому что все улетают в другой мир жить в телах Йитян )". The Yith
  buyer is the being itself through a time window (new art), replacing D-8's possessed scholar
  (C2); a new ending, the professor (perhaps everyone saved) swapping minds with the Yith and
  leaving in Yith bodies, joins E4; its unlock is OPEN (E7).
- D-60 The letter writer: "Горожанин, встреченный на 2-й день". One of the first townsfolk who come
  on day 2 is the letter writer and the cult's leader, a traitor inside; the clues must point at
  him fairly (E1). Whether he is crew is OPEN (E8).
- D-61 The professor's day action: "Ничего, сюжетная фигура (Recommended)" (B4).
- D-62 Later visitors: "Все по событиям". After day 5 every visitor is triggered by state (favour
  thresholds, clues, doom, relics held, the assistant's capture), none on a fixed day; the only
  fixed days stay the decided ones (buyers on days 3-5, the reveal's day-12 deadline, the
  finale). The lab's bot must reach each trigger (D3).
- D-63 Skirmish: "Переносим механики из сюжета, просто убираем сюжет, упрощаем всё до денег -
  любые комнаты открываются за бабло и тп и тд". Skirmish keeps its place (D-11) but takes the
  story's mechanics without the story, every gate turned into gold. **Reverses** D-11's "on LT-211
  rules", D-17's "Skirmish keeps LT-211" and revision 4's recommendation for Skirmish. Which
  mechanics carry over and how is settled by D-64 (G3); the lab, its bot and most tests run on
  Skirmish, so this touches them (G2).
- D-64 Skirmish rules (G3), the owner's four answers verbatim:
  - people: "Поток + найм за золото (Recommended)": the story's base stream plus hiring ordinary
    people for gold at the dock, one price, in place of the smugglers;
  - beam modes: "Все режимы открыты с начала": every mode, Darkness too, is open from day 1, with
    no purchase; only switching costs (D-51's flat price, first lighting free). Wing rooms are
    still imprinted by the mode lit when they are built, so the choice moves from "what to unlock"
    to "what to light while building wings";
  - buyers: "Одна лавка, без бонусов (Recommended)": one relic shop, relics for gold, no favour and
    no favour bonuses; waves shown as today (no hidden waves, no hints);
  - lab: "Старые правила как скрытая настройка (Recommended)": today's LT-211 rules stay runnable as
    a lab-only "classic" setting, hidden from the player, removed once the new Skirmish is tuned.
  The rest of G3's recommended column stands: posts then upgrade, two classes and initiation,
  every room for gold from day 1, relic ammo, bait and doom from day 1, veterans, crew moves and
  sleeping towers as in the story, start $300 and 4 ordinary people (the lab tunes it).
- D-65 Oil flare (task-list review, 2026-12-27): "Оставить, режим переименовать (Recommended)". The
  existing oil flare stays as is in both rulesets; the smugglers' beam mode is shown as "magnesium
  flare".
- D-66 Lighthouse upgrades (same review): "Без изменений (Recommended)". Beam-count upgrades stay
  as today in both rulesets; how a mode applies to a second beam is settled in LT-266's design.
- D-67 Task list (same review): "Утверждаю как есть (Recommended)". 22 tasks, LT-262..LT-283 (§11).

From LT-211 (approved, not reopened here): rooms are bought by day for gold; people are the crew
reserve, no wage, no losses; only the rifleman is open at the start; 20 waves; no day timer. In
**story mode** D-17 replaces the room tree, D-18 replaces dawn arrivals by beds and hiring for
gold, D-52 replaces buying towers outright by upgrading posts, and D-54 replaces crew kinds by two
classes (§9). ~~Skirmish keeps all of LT-211~~: since D-63 Skirmish takes these too, simplified to
money (G3).

## 1. The story in one paragraph

One campaign of 20 nights in 4 acts of 5, saved at the end of each act and autosaved every dawn;
a fallen lighthouse replays from the last dawn. Night 0 is a comic that ends on the board: the
professor and the assistant flee to the lighthouse, the keeper kills a creature, the first relic
flies into the counter. People are free and come by themselves (about 1 a dawn at first and 3 by
the end; gold cannot buy them); gold goes to rooms, towers and mode switches. People come in two
classes, ordinary and occultist; a room opens a tower kind and anyone of the right class can
retrain for it. **No tower is bought outright**: two people stand as a post on a hex, fight one
night, and from the next morning the post can be upgraded for gold into any opened tower of its
class. So day 1 (with $300) is limited by people: the professor and the assistant stand as the
first post, which becomes the first tower on day 2, when the first townsfolk arrive. From day 3
one buyer arrives a day, in an order that changes each playthrough; the first takes the wave-0
relic and gives its beam mode (flare, lens or horn) as a story gift, and each buyer teaches one
relic use (sale, then one-shot ammo, then bait). Every later sale pays gold and favour; 3 relics
to another buyer bring his mode, more favour brings people bonuses: more people (smugglers), fewer
crew per tower (the Yith, who comes in person through a time window), crewless defenders (Nodens).
Selling also raises doom in announced steps, each adding an enemy group to later nights. At every
dusk the player lights any owned mode; keeping it is free, a switch has one price, and the first
lighting of a new mode is free. Darkness joins once the letter writer is unmasked. Wing rooms,
from day 6, take the imprint of the mode lit that day for good and open the towers that work with
it; the two occult wings also initiate ordinary people into occultists, the only way to get them,
and the first occult post is a story scene. Occult towers need occultists and still drain sanity.
Waves are only partly known: each buyer hints at its own side, and the Searchlight, the assistant's
rumours and signs on the board fill the gap. By day people move freely between towers of their
class, a tower left empty sleeps, so the player keeps spare towers and mans the side the hints
point to; people who serve 3 nights become veterans, each making his tower hit 50 % harder. Nobody
dies. Visitors after day 5 come when the player's state triggers them. The assistant follows the
letters into town, at the risk of capture and a rescue night; 3 clues (or day 12 at the latest)
unmask the letter writer: a townsman who came on day 2, the cult's leader, who then sends
kidnappers whose wounds cost lighthouse HP and weigh on the ending. The last night is the cult's
full assault; the professor tells the truth, gives a false ritual or burns his notes, and doom
picks the better or worse version; a player close to the Yith may instead leave with them in Yith
bodies. Every ending only delays the Old Ones.

## 2. Story beat timeline

Recommended options applied where a beat depends on an OPEN part (marked "rec."). Waves follow the
LT-211 §5 curve (one new thing per night). Modes are lit each dusk (D-32, D-51). Every dawn is an
autosave (D-58). A tower always comes from a post that stood one night (D-52).

| day / night | beat | what unlocks |
|---|---|---|
| night 0 | comic: arrival, failed search, flight, keeper's call; the last seconds on the board: the keeper shoots the creature, the relic flies to the counter (D-49) | relic counter, first relic |
| day 1 | professor: "the cult grows stronger"; keeper: "we need people"; the Keeper's quarters cleared (D-48); $300 (D-46) | the professor and the assistant stand as the first post (D-47); Rifleman opened; core rooms for gold |
| nights 1-5 | **act 1**: plain beam until the gift; core rooms only (D-21); about 1 ordinary person per dawn (D-31) | posts and crew moves by day (D-45, D-52) |
| night 1 | wave 1, very easy (land), held by the one post | relic drops (no sale) |
| day 2 | first townsfolk arrive, as the arrival schedule shows; the letter writer is among them, unrecognised (D-60) | first post upgraded into the first tower (D-52); arrival schedule visible |
| night 2 | wave 2, easy (sea front appears) | |
| day 3 | first buyer arrives, one of the three at random (D-26); takes the wave-0 relic and gives its beam mode (D-25); teaches the sale (D-40) | relic sale for gold + favour; doom steps (D-38); that buyer's hints (D-27, D-34); gifted mode lit free from this dusk (D-51) |
| day 4 | second buyer arrives (D-26), teaches one-shot ammo (D-40); the cast leave the crew (rec., A5); assistant's first trip into town (a letter clue or a rumour, D-28; capture possible, D-44) | second buyer's favour and hints |
| day 5 | third buyer arrives (D-26), teaches bait (D-40) | third buyer's favour and hints |
| about days 5-8 | 3 relics to a second buyer (D-33) | that buyer's mode, first lighting free |
| after night 5 | **save point 1** (save and title card only) | wing rooms open (D-21), each imprinted by the mode lit on its build day |
| day 6 or later | first occult wing built (Library or Ritual chamber): story scene, the first occult post (rec., B11) | initiation of ordinary people into occultists, about one a day (D-55); occult towers from the next morning |
| nights 6-10 | **act 2**; about 2 people per dawn; flyers from night 9; letter clues pile up; first veterans, moved to the side the hints name | favour tier 2 (6 relics): first people bonus |
| day 7-12 | reveal at the 3rd clue, day 12 at the latest (D-42): the day-2 townsman wrote the letters and leads the cult; he flees (rec., E8) | Darkness learned, first lighting free (D-22, D-51); kidnappers from the next night, 1-2 about every second night (D-50) |
| after nights 10 and 15 | **save points 2 and 3** (saves only) | |
| days 11-19 | **acts 3-4**: today's waves 1-10 (LT-211 §5); about 3 people per dawn in act 4; visitors triggered by state (D-62); rescue night if the assistant was captured (D-44) | favour tier 3 (10 relics), Nodens' allied night-gaunts (D-37); remaining wings |
| night 20 | finale: the cult's full assault, then the professor's choice | one of up to 6 epilogues (D-43), or the Yith ending (D-59; unlock rec. E7) |

## 3. (a) Opening and wave 0

DECIDED: D-1 to D-4, D-46 to D-49.

### A1 DECIDED: form of wave 0 (D-49)

**Comic, then the board** ("Комикс, потом поле (Recommended)"): still panels for the town, the
failed search, the flight and the keeper's call (click to advance), then the last seconds on the
real board: the creature walks the land path, the keeper's shot, the relic token flies into the
counter. The counter is taught in the real UI. Not taken: comic only; the whole scene on the
board. Cost: two presentation tools for one scene (panel art plus a short scripted board moment).

### A2 DECIDED: who the "2 people" of day 1 are (D-47)

**The professor and the assistant** ("Профессор и помощник (Recommended)"). On day 1 they stand as
the first post (D-52); it fights night 1 and from day 2 can be upgraded into the first tower. They
count as two ordinary people for crew purposes while they serve. When they leave the crew is A5.
Not taken: two riflemen given by the story; the keeper and the assistant.

### A3 DECIDED: the riflemen room is the Keeper's quarters (D-48)

**Same room, story presentation** ("Это Покои смотрителя (Recommended)"): LT-211's built-in
Keeper's quarters are the room the outline "clears" on day 1; a panel shows it cleared. No new
room, no rule change. Since D-54 it opens the Rifleman kind (any ordinary post can become a
Rifleman tower), not riflemen beds. The room must look different before and after clearing.

### A4 DECIDED: starting gold (D-46)

**$300, as in the normal game.** The owner, verbatim: "люди у нас не стоят денег получается,
потому что сами приходят - бабло идет только на комнаты и строительство башен"; then "$300, как
в обычной игре (Recommended)". People are free, so gold buys only rooms, post upgrades into
towers and mode switches. Day 1 is limited by **people, not gold**: 2 people make one post, and
no tower can be bought outright (D-52). With $300 the player can already buy a core room on day 1
(for example the Boathouse, to make the first post a Harpooner on day 2). Revision 4's
recommended $90 is dropped. Risk: the lab checks that one post holds night 1 (today's post: 2
crew, damage 6, fire interval 0.8, `data/crew.json` `post`) and one tower plus one post night 2.

### A5 OPEN: when the professor and the assistant leave the crew

They stand as the first post (D-47). The professor has no day action (D-61) and the assistant goes
into town by day from day 4 (D-28, D-44). A trip is by day, so it empties no tower at night,
except when he is captured and held until the rescue night.

1. **Both leave at the dawn of day 4**, when the trips start; that dawn's arrival row brings 2
   extra townsfolk who take their places, so the pool does not shrink. After that the cast are
   story figures only and a capture never leaves a hole in a tower.
2. **They stay ordinary crew all campaign**: the assistant is back by dusk after a trip; if he is
   captured, his tower is partly crewed until the player moves someone in or the rescue night
   frees him.
3. **The player takes them off by a move whenever he likes**; the assistant can go into town only
   on a day he is not crew.

Recommended: **1**. The story figures stay out of the crew screen after the tutorial, and a
capture costs a trip, not a crew. Risk: a scripted swap on day 4 the player might not expect; the
row must read on the arrival schedule from day 2.

## 4. (b) People and refugees

DECIDED: D-5, D-7, D-18, D-19 (revived by D-45), D-20, D-30, D-31, D-35, D-45, D-46, D-52 to
D-57, D-61; LT-211 §4 (no wage; no losses) where these do not replace it. D-29 (squads as an
optional seed) is superseded by D-52 (posts are the only way to a tower).

### B1 DECIDED: how people arrive (D-18, D-54)

- **Fixed base stream on a visible arrival schedule** (round C, C9/H2). A board, readable from
  day 2, lists the coming dawns and how many people arrive. Everyone who arrives is an
  **ordinary** person (D-54); occultists come only by initiation (D-55, B12). The base rows are
  fixed and cannot be bought. Story visitors (D-7, D-62) appear on it as named rows.
- **Buyers change the schedule**: the smugglers' favour adds rows (tiers 2-3); the other buyers'
  bonuses are crew efficiency and crewless defenders (§5 C3), not rows.
- Not taken: per-room dawn arrivals up to beds (LT-211 rule), a dawn queue of groups to admit
  (run 2 H2), the professor's letters (run 2 C5/H8), lamp colour deciding arrivals (run 2 H1).
  Revision 4's "rows of a kind wait at the dock until its room stands" is gone: there are no kinds
  of people any more.

### B2 DECIDED: people are free; no hiring for gold (D-18, D-46)

People come only from the arrival schedule, story visitors and the smugglers' extra rows, and cost
nothing ("люди у нас не стоят денег получается, потому что сами приходят"). Gold goes to rooms,
post upgrades and mode switches. (Skirmish may hire for gold, G3.)

### B5 DECIDED: size of the base stream (D-31)

**Grows by act**: about 1 person per dawn in act 1, 2 in acts 2-3, 3 in act 4 (about 40 over the
campaign before smuggler rows). Numbers are examples; the lab tunes them and checks that a branch
without the smugglers can still man the towers that hold night 9. Not taken: a flat 1 per dawn
(about 20), a flat 2 per dawn (about 40).

### B12 DECIDED: two classes of people (D-54, D-55, D-56)

The owner, verbatim: "Я думаю что у нас люди делятся только на 2 категории: обычные /
оккультные. Специализация добавляется только комнатамми, предполагается что любой может
переучится на гарпунщика или на динамитчика. Соответственно простые посты - могут расти в любую
открытую башню, а оккультные - в любую открытую оккультнуюю".

- **Ordinary people** man posts and every **mundane** tower: Rifleman, Harpooner, Dynamite crew,
  Coast battery, Searchlight (all `kind: mundane` in `data/towers.json`). A room opens a kind; any
  ordinary person can retrain for it, free. So in story mode the per-kind crews of
  `data/crew.json` (riflemen, harpooners, sappers, gunners, initiates) are no longer separate
  people; only the crew size per tower stays (2; the Coast battery 3).
- **Occultists** man occult posts and every **occult** tower: Elder Sign, Necronomicon Reader,
  Tillinghast Resonator, Silver Key Gate, Summoning Circle (`kind: occult`). The owner: "они
  должны руководить всей этой мистикой", so they stay in their tower and run it. The Circle's
  initiates are simply occultists.
- **Where occultists come from** ("Из обычных, через оккультную комнату (Recommended)"): by day,
  while an occult room stands (the Library or the Ritual chamber wing, D-17), an ordinary person
  from the reserve can be initiated into an occultist; example one a day (the lab
  tunes it); one way. Wings open from day 6 (D-21), so occultists exist from day 6 at the
  earliest and occult towers from day 7 (a post stands one night first). The first ones come from
  a story scene (B11).
- **Sanity stays** ("Остаётся (Recommended)"): occult towers need occultists **and** drain the
  shared sanity pool as today (madness at zero). Occultists are the second limit on the occult
  side, sanity the third.
- **Crew sizes** of towers that have no crew today (the Searchlight and four occult towers) are
  OPEN (B13). Whether a veteran keeps his bonus in another tower kind, and whether occultists may
  stand in mundane towers, is OPEN (B10).
- Not taken: separate people per tower kind (revision 4); occultists arriving on the schedule.

### B7 DECIDED: outposts, the only way to build a tower (D-52, D-53)

The owner, verbatim: "У нас теперь механика такая - сперва ставим пост людей, они отстреливаются
1 волну, на утро - там можно сделать апгрейд до башни. Так что просто строить башни нельзя -
только через форпост". Built on today's **reserve post** (`data/crew.json` `post`: 2 crew, a weak
rifle, gone at dawn), which now stays.

- **A post**: by day the player places 2 free people of one class on a hex, no gold. An ordinary
  post fires a weak rifle (today's post); an occult post a weak occult bolt (draft: no sanity
  drain; the lab sets it). It stays where it is night after night until upgraded or recalled.
- **Upgrade**: a post that has fought at least one night can, any later morning, be upgraded for
  the tower's gold price into a level-1 tower on the same hex: an ordinary post into **any
  mundane tower its rooms have opened**, an occult post into **any opened occult tower** (D-54).
  Rooms, wings and imprints still decide which towers exist (D-17). A Coast battery needs a third
  person moved in; until then it is partly crewed (B8).
- **Recall**: by day a post can be recalled for free; its people go back to the reserve.
- **No other way to build**: towers cannot be bought directly, and none is ever built empty. This
  settles revision 4's B9: a tower stands empty only when the player moves its crew off (D-45).
- **Veterans**: nights in a post count toward a veteran's 3 and carry into the tower (D-35, B6).
- **Occult posts** ("Через оккультный пост, и ему нужны оккультисты"): the same route for the
  occult towers; the first occult posts come from a story scene (B11).
- For the player: every tower is tried for a night as a post first, and gold is committed where
  it worked. Since D-45 posts, towers and the reserve are one pool by day.

Replaces D-29's "cheap seed" (squads were optional; now the post is the only route). Not taken:
towers bought outright; only veteran posts upgrading. Risks: a new threat is answered one night
late (a post the first night, the tower the next), which the top-tier hints for tomorrow (D-34)
and crew moves soften; the lab checks posts alone do not hold night 9 (a rifle post hits flyers
weakly, so the anti-air rule D-13 is unchanged); the bot must learn "post, then upgrade".

### B6 DECIDED: what a veteran does (D-20, D-30, D-35)

- A person who serves **3 nights on the same tower or post** becomes a veteran (3 is the lab's
  starting number). Nights in a post count and carry over when it is upgraded (B7, D-35).
- **Each veteran in a tower's crew adds +50 % damage**: a 2-crew tower with two veterans deals
  +100 %.
- **The status belongs to the person** (D-35): a moved veteran keeps it and adds +50 % from his
  first night on the new tower; only a newcomer's count toward the 3 nights restarts on a move.
  Moves are free by day (D-45, B8). Whether the bonus holds in a tower of another kind (a veteran
  rifleman moved to a Harpooner, now that anyone can retrain) is OPEN (B10).
- **Interplay with the Yith's bonus** (tier 2: upgraded towers need 1 fewer crew, D-18): a 2-crew
  tower can then run on 1 veteran (+50 %) at full rate and free a person, or keep 2 veterans
  (+100 %). A tower's normal crew is its maximum; the bonus lowers what counts as fully manned,
  so on an upgraded tower 1 of 2 is no longer the weaker "partly crewed" state of D-45. The
  owner's example ("оставить 2х ветеранов в башне") fits it.
- Not taken: a veteran counting as 2 crew (round C, H7 patch); wounds and named people (rest of
  H7), since people are not lost (B3); losing the status or a settling-in night on a move.
- Risk: +50 % per veteran snowballs the earliest towers, and free moves let a few veterans follow
  tonight's threat every day. The lab tests ×2 and ÷2 of the bonus and of the 3 nights next to the
  baseline (local rule: double or halve first), and checks the Yith's crew bonuses plus veterans
  do not make the late game trivial.

### B8 DECIDED: moving people between towers (D-35, D-45, D-54)

The owner's idea: knowing a wave comes from the sea, take people off the land towers and put them
on the coast ("Роль людей и микроменеджемент ветеранов увеличивается").

- **Moves are free by day** ("Бесплатно днём (Recommended)"): ordinary people move between any
  mundane towers, ordinary posts and the reserve; occultists between occult towers, occult posts
  and the reserve (D-54). No moves at night.
- **An empty tower sleeps** ("Спит до возвращения людей (Recommended)"): it keeps its hex and
  level but does not fire until people return. A **partly crewed** tower (1 of 2, or 1-2 of a
  Coast battery's 3) fires weaker; the example is damage in proportion to the crew present, the
  lab sets the curve. The Yith's tier-2 bonus lowers the crew that counts as full (B6).
- **Every tower has a crew now** (D-53, D-54): the Searchlight and the occult towers, crewless in
  revision 4, take part (sizes B13).
- **Veterans keep their status** on a move and nights in a post count (D-35, B6).
- **Consequence**: a player may own more towers than people, but each one first stood a night as
  a post (B7); spare towers come from moving a crew off after the upgrade. Gold buys towers;
  people are the real limit. Crew moves are the cheap daily answer to a side hint, the paid mode
  switch (D-32) the dearer one.

Not taken: a gold or a night's cost per move; an empty tower that fires weakly or decays; building
a tower empty (D-52 forbids it). Risks: daily reshuffling becomes a chore, so the day screen needs
fast moves (drag a person, or "man the sea side" in one action); the lab checks that a player who
never moves anyone is not far behind.

### B3 DECIDED: no deaths (D-57)

**"Нет, только плен помощника (Recommended)"**: people are never killed. The only loss is a story
event, the assistant's capture with a rescue night (D-44). A tower stands empty only by the
player's choice (D-45). Not taken: each creature at the lighthouse kills one; losses on story
nights. Risk: no emotional weight on people; the doom counter, the kidnappers and the veterans'
value carry the pressure.

### B4 DECIDED: the professor has no day action (D-61)

**"Ничего, сюжетная фигура (Recommended)"**: the professor appears in scenes and makes the final
choice; he does nothing in the day loop. The days already hold the sale, the mode switch, posts,
crew moves, initiation and the assistant's trip. A kidnapper's wound therefore costs lighthouse HP
and weighs on the ending (D-50), not a day action. Not taken: daily hypotheses (C12/H5, the
strongest later addition); letters for help (run 2 C5/H8).

### B10 OPEN: veterans and occultists across tower kinds

Anyone ordinary can retrain for any opened mundane tower (D-54), so a moved veteran may land in a
tower of another kind.

A veteran in a tower of another kind:

1. **Keeps the full +50 % in any tower of his class**: the status belongs to the person (D-35),
   and retraining is free in the owner's model. An initiated veteran stays a veteran as an
   occultist.
2. **Keeps the status, but full bonus only in the kind where he earned it**, half elsewhere.
3. **A move to another kind restarts his 3 nights.**

Occultists in mundane towers:

1. **No**: each class mans only its own towers and posts (the owner: occultists "должны руководить
   всей этой мистикой").
2. **Yes, as ordinary crew** (an occultist can always fire a rifle), but not the other way round.

Recommended: **1 and 1**. One rule to show, matches "любой может переучится" and keeps the
classes distinct. Risk: veterans follow every threat across kinds; the lab's ×2 / ÷2 runs on the
bonus (B6) cover it, and option 2 is the fallback.

### B11 OPEN: the story beat of the first occult post

The owner: "Первые оккультные посты - тоже надо прописать сюжетно". Occultists need an occult
room (D-55), and occult rooms are wings from day 6 (D-21).

1. **When the first occult wing (Library or Ritual chamber) is built**: a scene, the professor
   reads the first rite with two volunteers from the reserve; they become occultists and stand as
   the first occult post at once (no initiation day spent). It ties the class to the room that
   makes it and fits "visitors by events" (D-62).
2. **At the reveal** (day 7-12): two cultists defect with the cult's secret, together with
   Darkness (D-22); they are the first occultists, and the occult room initiates more after that.
   Ties the occult side to Darkness, but a player who built an occult wing on day 6 waits for it.
3. **A triggered visitor**: a Miskatonic librarian (or a Nodens servant) who comes once an occult
   wing stands and initiates the first two.

Recommended: **1**. No waiting, no new character, and the player sees why the room matters.
Risk: a player who never builds an occult wing never meets occultists; that is a mundane branch,
and the lab checks it still holds (D-13; the Powder store's Dynamite, Coast battery and Marksman
plus the core towers).

### B13 OPEN: crew size of the Searchlight and the occult towers

Today only riflemen, harpooners, sappers (2), gunners (3) and the Circle's initiates (2) crew
towers; the Searchlight, Elder Sign, Necronomicon Reader, Resonator and Silver Key Gate have none.
Every tower now comes from a 2-person post (D-52).

1. **Occult towers 2 occultists, the Searchlight 1 ordinary person**: the occult side matches the
   Circle and the post; upgrading a post into the Searchlight frees one person, so scouting stays
   cheap in people.
2. **Everything 2** (the Coast battery 3): one number for every tower; the Searchlight costs two
   people.
3. **Occult towers 1 occultist** (occultists are scarce, about one a day), the Searchlight 1.

Recommended: **1**. Keeps the post-to-tower step simple and the Searchlight from being a costly
must-build (D9 risk). Risk: occult towers become slow to staff at one initiation a day; the lab
tunes the initiation rate first, option 3 is the fallback.

## 5. (c) Buyers and the relic economy

DECIDED: D-4, D-6, D-8, D-12, D-14, D-18, D-25, D-26, D-27, D-33, D-34, D-37 to D-40.

### C1 DECIDED: when the three buyers arrive (D-25, D-26)

**One a day, on days 3, 4 and 5, in an order that changes between playthroughs.** The first to
arrive takes the wave-0 relic and gives its beam mode as a story gift (D-25), and starts hinting at
its side at once (the gift counts as the first sale, D-27). So the first branch varies by run, and
on days 3-4 the first buyer has no rival. Cost: the arrival and gift scene is written three times,
once per buyer, and the day-3 to day-5 dialogue must read in any order. Not taken: all three on
day 3; the second and third buyers gated by conditions.

### C2 DECIDED: what the Yith buyer is (D-59)

**The Yith itself, through a time window**: a cone-shaped being of the Great Race seen through a
window in time, not the Yith-possessed Miskatonic scholar of D-8. The owner: "Давай возьмем Йита
из окна времени". He also opens the Yith ending (E4, E7). Since D-26 he is not always the first
buyer. Not taken: the possessed scholar; the Mi-Go. Cost: **new creature art** (the being and the
window) and scenes written for a non-human speaker. "Good forces" still read as ambiguous, which
suits the setting.

### C3 DECIDED: what each buyer pays (D-12, D-14, D-18)

Every sale pays today's gold price to whichever buyer takes it and adds favour with that buyer.
Favour tiers (example: 3 / 6 / 10 relics sold to one buyer):

| buyer | tier 1 | tier 2 (6) | tier 3 (10) |
|---|---|---|---|
| Zadok's smugglers | flare mode; its wing imprints cheaper | extra rows of ordinary people on the arrival schedule | more extra rows |
| The Yith | lens mode; its wing imprints cheaper | upgraded (level 2+) towers of either class need 1 fewer crew | one crew mans two adjacent towers of its class |
| Nodens' servants | horn mode; its wing imprints cheaper | crewless defenders: sea sentinels | crewless defenders: night-gaunt allies each night (C4) |

**Tier 1 depends on arrival order (D-25).** The first buyer to arrive gives its tier 1 (the mode)
at once, for the wave-0 relic; that relic counts as its first favour, so its tiers 2 and 3 still
sit at 6 and 10 relics. The other two buyers give their mode at 3 relics (D-33, C8). On top of
the table, **every buyer hints at its own side of the coming waves** from its first sale, more
accurately as favour grows (D-27, D-34). The Yith's tier 3 also unlocks the Yith ending (rec.,
E7).

**Re-checked against the two people classes (D-54)**: the smugglers' rows bring ordinary people
only, so occultists still come only by initiation (D-55); the Yith's crew bonuses apply to both
classes (an upgraded occult tower runs on 1 occultist, which eases the initiation bottleneck);
Nodens' defenders need no people of either class. People cost no gold (D-46), so these are the
only ways besides the base stream to get more hands. Which bonus sits at tier 2 and which at tier
3 is a draft; the lab may swap them. Dropped from revision 1: the scholar's room blueprints and
letter clues, the smugglers' recruits of roomless kinds (there are no kinds any more) and cheaper
mundane rooms. Risk: gold is the same everywhere, so the choice is about the tiers; the lab checks
that no buyer is always best, now including the Yith ending's pull.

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
D-17 (imprinted wings), D-21 to D-25, D-27, D-28, D-32 to D-34, D-36, D-51, D-54, D-55, D-62
(answers below).

### D1 DECIDED: what a branch is (D-14, D-15, D-17, D-32)

- **Beam modes.** Flare (smugglers), lens (the Yith), horn (Nodens), each the buyer's tier-1
  reward (the first buyer to arrive gives it as a story gift, D-25), plus Darkness from the reveal
  (D-22). Act 1 runs on today's plain beam until the story gift. At each dusk the player lights
  one owned mode; keeping it is free, a switch has one price and the first lighting of a new mode is
  free (D-32, D-51, D11).
- **Rooms.** Core rooms, gold only and the same in every branch: Keeper's quarters (Rifleman),
  Boathouse (Harpooner), Lamp shed (Searchlight), Shooting range (Rifleman L3 b Gangsters). Since
  D-54 a room opens a tower kind, not beds: any ordinary post can become any mundane tower its
  rooms have opened, any occult post any opened occult tower. Three wing rooms take the imprint of the mode lit when they are built: **Powder
  store** (folds in Powder store, Watch gallery, Gun yard), **Library** (Library, Tillinghast's
  laboratory, Observatory), **Ritual chamber** (Sigil room, Shrine, Ritual chamber; the Shrine's
  night luck becomes part of it in every imprint). The Powder store opens mundane towers (manned
  by ordinary people); the Library and the Ritual chamber open occult towers (manned by
  occultists) and are the **occult rooms** where ordinary people are initiated (D-55). Each wing is
  built once; an imprint opens a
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

### D3 DECIDED: visitors after day 5 (D-62)

**All triggered by state** ("Все по событиям"): after day 5 no visitor comes on a fixed day; each
comes when the player's state reaches its trigger (a buyer's favour threshold, a relic kind held,
the assistant's clues or capture, a doom step, the first occult wing, B11). The fixed days stay
only those already decided: the buyers on days 3-5 (D-26), the reveal's day-12 deadline (D-42)
and the finale. Not taken: a mix with fixed story days; all scripted by day. Risks: every run
differs, so each visitor needs a trigger the lab's bot can reach (the lab lists which triggers
fired per seed and flags any that never fire), and a visitor's scene must read whatever day it
lands on.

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
- Since D-54 and D-55 the Library and Ritual chamber cells are occult towers that need occultists,
  made one a day by initiation; a set whose flyer answer sits in an occult wing has it later and
  thinner than the Powder store's ordinary crews. The lab checks the earliest occult tower (day 7:
  wing on day 6, first occult post that night, upgrade next morning) against night 9.

### D6 DECIDED: wing rooms before the first mode is lit (D-21)

**Wings open only from save point 1** (night 6), when a mode is lit; act 1 is core rooms only; an
imprint is fixed for good. Every player has a mode by then (the story gift, D-25). Act 1 has only
3 towers (Rifleman, Harpooner, Searchlight); LT-211 §5 targets a rifleman-only bot losing 0 of 20
before wave 10, so nights 1-5 are safe; since D-52 every tower comes a night after its post, and
night 1 is held by one post (D-46), which the lab rechecks. Occult towers exist from day 7 at the
earliest (B12). Not taken: wings under the plain beam with a weak neutral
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
- **The Yith**: both sides, but much less reliable, with a high share of wrong hints that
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
The price is one flat sum, the first lighting of a new mode free (D-51, D13).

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

### D13 DECIDED: the switch price in detail (D-51)

**One flat price, the first lighting free** ("Одна цена, первое включение бесплатно
(Recommended)"): every switch at dusk, to any owned mode, Darkness or back to the plain beam,
costs the same gold (example $40, the lab tunes it); the first lighting of a newly earned mode
(the gift, a mode bought with favour, Darkness at the reveal) is free. Not taken: no free first
lighting; a price rising with each switch in the act. Risk: if the price is too low, players
switch every night and the imprint price is trivial; the rising price is the fallback if the
lab's nightly bot switches every night.

## 7. (e) The letter writer and the endings

DECIDED: D-9, D-41 to D-44, D-50, D-59, D-60.

### E1 DECIDED: when the writer is revealed (D-42)

**Clue-driven with a latest day**: the assistant's trips gather letter clues; the 3rd clue
unmasks the writer as the cult's leader (as soon as day 7), otherwise the reveal comes on day 12.
The reveal teaches Darkness (D-22), first lit free from that dusk (D-51). Each trip spent on a
rumour (D-28) or lost to capture (D-44) delays it. Since D-60 the writer is a townsman the player
met on day 2, so the clues must point at him fairly (handwriting, a detail of the letters only he
could know) without giving him away before the 3rd. Not taken: a fixed day 10; the finale only.
Risk: an early reveal changes the second half's text; two variants to write.

### E2 DECIDED: the kidnapper, the cult's hunt for the professor (D-41, D-50)

**A new kidnapper enemy** ("Новый враг-похититель"): a cult abductor that heads for the
lighthouse; if it reaches it, the professor is wounded. Round 8 set the rest: "Урон маяку + минус
к концовке, с раскрытия (Recommended)".

- **A wound** costs lighthouse HP like any creature that gets through, but more (example 3), and
  counts against the ending: wounds weigh the better or worse version together with doom (D-43).
  The professor has no day action to lose (D-61).
- **When**: from the reveal on (D-42, day 7-12), 1-2 kidnappers on about every second night, more
  as doom grows; none before the cult shows its hand. With the writer a townsman inside the
  lighthouse until the reveal (D-60), the story reads: unmasked, he flees and sends abductors.
- **Its side**: the town (land), so the smugglers' hints show it (D-27).

Not taken: front weight by the professor's room; the professor missing a day action; three wounds
and a rescue; kidnappers from night 1 or only on story nights. Cost: **new enemy art** (a
brushwork sprite; the art-studio sketch route is the owner's way for new enemies), a new enemy in
`data/enemies.json`. Risks: the kidnapper must read as different from other cultists at game size;
the lab checks one or two a night do not make the land side the only one worth manning.

### E3 DECIDED: the risk of the assistant's trip (D-44)

**Captured, then a rescue night**: a trip can fail (example 1 in 4); the assistant is held and no
trips happen until a special night is held to dawn, which frees him; he is never lost for good.
Not taken: wounded for 2 days; lost for good. Risk: the rescue night is new content (its own wave
and text).

### E4 DECIDED: endings (D-43, D-59)

**3 final choices x 2 versions = up to 6 short epilogues.** The professor tells the truth (the
cult gets the ritual, the light holds this time), gives a false ritual (the cult is broken, the
professor marked), or burns his notes (the cult loses its prize, the town is lost). Doom (relics
sold, D-38) and the professor's wounds (D-50) pick the better or worse version: how much
survives. Every ending only delays the Old Ones, never defeats them; owner-confirmed.

**The Yith ending** (D-59, the owner's addition): the professor, and perhaps all the people saved
at the lighthouse, swap minds with the Yith and leave to live in Yith bodies in another world:
"один из неплохих исходов". It escapes the Old Ones rather than defeats them, so it keeps the
rule above. How it is unlocked and how it fits the 3 x 2 grid is E7. Not taken: one ending per
dominant buyer; one fixed ending. Risk: 6-8 epilogues to write (2-4 panels each).

### E7 OPEN: how the Yith ending is unlocked

1. **A fourth final choice, open only at the Yith's top favour** (tier 3, 10 relics sold to him):
   "leave with the Yith". Its better version (low doom, few wounds) takes everyone saved; its worse
   version only the professor. Up to 8 epilogues.
2. **The better version of one existing choice**: with high Yith favour, burning the notes ends
   with the professor escaping into a Yith body instead of staying. Still 6 epilogues, but the
   swap is easy to miss.
3. **A fourth choice open to everyone who met the Yith**, its version set by Yith favour instead
   of doom.

Recommended: **1**. A visible reward for courting the Yith, and the "all saved people" version
answers the owner's "а может и все спасенные люди". Risk: the Yith gains an extra pull over the
other buyers (D-39 has no rivalry, so only relic scarcity balances it); 2 more epilogues; the lab
checks the Yith is not always the best buyer.

### E8 OPEN: is the letter writer one of the player's crew

D-60 makes him one of the townsfolk who arrive on day 2.

1. **A named townsman who is not crew**: he arrives with the day-2 townsfolk, helps the professor
   with the letters and lives in the lighthouse; at the reveal he flees. No crew is lost (D-57),
   and the people count stays simple for the lab.
2. **One of the player's people**, shown by name on the crew screen; at the reveal he leaves his
   tower (maybe a veteran): the strongest twist, but a loss of crew the player did not choose.
3. **Crew, replaced at the reveal** by a free townsman, so the twist lands on a named person but
   the pool does not shrink.

Recommended: **1**. Keeps "nobody is lost" and still puts him on screen from day 2. Risk: a
non-crew named townsman is the obvious suspect; the writing must give 2-3 other named townsfolk
scenes too.

## 8. (f) and (g): what persists, and the current single run

DECIDED: D-10, D-11 (rules changed by D-63), D-58, D-63.

### F1 DECIDED: campaign shape (D-10)

One 20-night campaign in 4 acts of 5 nights. Everything persists (rooms, people, relics, gold,
favour, doom); an act ends in a title card and a save point. Since D-32 the beam mode is picked
each dusk, not at the save point (D11). Uses LT-211's 20 waves as they are. A run of 2-3 hours
needs saving, which the game does not have yet (dawn autosaves, F2). Not taken: separate chapters
with partial carryover, short chapters cut from the 20 waves.

### F2 DECIDED: what happens when the lighthouse falls (D-58)

**Retry from the last dawn** ("Повтор с последнего рассвета (Recommended)"): the game autosaves
every dawn, besides the act save points, and a fallen lighthouse replays the night from that
dawn's day. Not taken: retry from the act start; fail forward. Risk: a player can retry a night
until lucky; fine for a story mode. Cost: a save that holds the whole state (rooms, posts, towers,
people and veterans, relics, favour, doom, clues, the assistant's state).

### G1 DECIDED: the current single run is kept as Skirmish (D-11, D-63)

Kept as a separate **Skirmish** mode, open from the start, with no story. Revision 4 kept it on
LT-211 rules; **D-63 changes that**: it gets the story's mechanics, simplified to money (G2, G3).
Not taken: unlock after the story, drop it.

### G2 DECIDED: Skirmish gets the story's rules (D-63)

The owner, verbatim: "Переносим механики из сюжета, просто убираем сюжет, упрощаем всё до денег -
любые комнаты открываются за бабло и тп и тд". Reverses revision 4's recommendation (Skirmish stays
LT-211) and D-17's "Skirmish keeps LT-211". The story is removed (no comic, cast, scripted days,
assistant, reveal, kidnapper, endings); every gate the story uses (favour, buyer arrival days,
clues) becomes gold. Which mechanic carries over and how is G3.

**Cost flagged**: the balance lab (`tools/balance/`), its bot and most tests run on Skirmish today.
Posts-then-upgrade, two classes, crew moves, sleeping towers and beam modes change the bot's
strategy and every baseline; LT-211 numbers stop being a control arm unless the current rules stay
runnable.

### G3 DECIDED: which mechanics Skirmish takes, and how each becomes money (D-64)

| mechanic | Skirmish (recommended) | alternative |
|---|---|---|
| Posts, then upgrade into a tower (D-52) | as in the story | towers also bought outright |
| Two classes; initiation in an occult room (D-54, D-55) | as in the story | occultists hired for gold |
| People supply | the story's base stream plus **hiring ordinary people for gold** at the dock (one price) in place of the smugglers' rows | hiring only (LT-211); stream only |
| Rooms (core plus three wings, D-17) | every room for gold from day 1; wings still imprinted by the lit mode | LT-211's 13-room tree |
| Beam modes (D-14, D-32) | ~~bought once for gold~~ **every mode, Darkness too, open from day 1 (D-64)**; switching as in the story (D-51) | modes left out |
| Buyers and favour (D-12) | one relic shop: relics sold for gold, no favour; the favour bonuses (rows, crew efficiency, crewless defenders) left out in v1 | the bonuses sold for gold |
| Relic ammo and bait (D-40), doom (D-38) | all from day 1; sales raise doom | sale only, no doom |
| Hidden waves, hints (D-16, D-27) | waves shown as today (hints belong to the buyers) | hidden, with the Searchlight and signs only |
| Veterans, crew moves, sleeping towers (D-30, D-45) | as in the story | |
| Start | $300 and 4 ordinary people (two posts); the lab tunes it | $300 and 2 people |
| Lab control arm | keep today's LT-211 rules runnable as a **lab-only "classic" setting** until the new Skirmish is tuned | no control; re-baseline at once |

**Decided (D-64)**: the middle column, except beam modes, which are all open from day 1. It carries everything that is not story, turns favour and
story gates into gold, and keeps the lab's old baseline for comparison. Risk: Skirmish becomes a
large task of its own (bot, lab, tests), and without buyers the beam modes and wings are tuned
under different economics than the story; the lab must run both modes.

## 9. Conflicts with LT-211

Story mode; since D-63 Skirmish takes most of the same changes too (G3).

| LT-211 | story mode | where |
|---|---|---|
| Starting gold $300 | same $300; day 1 is limited by people (one post) | DECIDED D-46 |
| Keeper's quarters built in | the same room, shown cleared on day 1 | DECIDED D-48 |
| Relics sold from day 1 | no sale before day 3 | DECIDED D-4 |
| 13-room unlock tree, all by gold (NQ3) | 4 core rooms by gold plus 3 wing rooms (from night 6) imprinted by the lit beam mode | DECIDED D-17, D-21, D-23 |
| A tower bought for gold on any free hex | a tower only by upgrading a post that stood one night; never built empty | DECIDED D-52, D-53 |
| One beam that helps mundane towers | beam modes (flare, lens, horn; the first a story gift, the others at 3 relics) and Darkness (from the reveal), picked each dusk; one switch price, the first lighting of a new mode free | DECIDED D-14, D-15, D-22, D-25, D-32, D-33, D-51 |
| Arrivals at dawn, +1 per people room up to beds | fixed base stream of ordinary people growing 1 -> 2 -> 3 a dawn on a visible arrival schedule; smugglers add rows | DECIDED D-18, D-31, D-54 |
| Hiring for gold while the room stands | people are free; no hiring | DECIDED D-18, D-46 |
| A crew kind per tower (riflemen, harpooners, sappers, gunners, initiates) | two classes, ordinary and occultist; rooms open tower kinds, anyone of the class retrains; occultists only by initiation in an occult room | DECIDED D-54, D-55; edges B10 |
| Searchlight and four occult towers need no crew | every tower has a crew; occult towers need occultists and still drain sanity | DECIDED D-53, D-56; sizes B13 |
| One person = one crew, crew per tower fixed, a tower always manned | veterans (+50 % damage each, kept on a move); people move freely between towers of their class by day; empty towers sleep, partly crewed ones fire weaker; the Yith's crew bonuses; Nodens' crewless defenders | DECIDED D-18, D-30, D-35, D-45 |
| Free people stand as night posts, gone at dawn | posts stay, and are the only way to a tower | DECIDED D-52 |
| Wave composition known before dusk | waves partly hidden; buyer hints by side, Searchlight, rumours, signs | DECIDED D-16, D-27, D-28, D-34 |
| Relics: sale only | sale, one-shot ammo, bait; sales raise doom in steps that add enemy groups | DECIDED D-8, D-38, D-40 |
| Enemy roster | a kidnapper from the reveal on; a wound costs lighthouse HP and weighs on the ending | DECIDED D-41, D-50 |
| No losses | still no deaths; only the assistant's capture and a rescue night | DECIDED D-44, D-57 |
| No saves, one run | act save points plus a dawn autosave; a fall replays from the last dawn | DECIDED D-10, D-58 |

## 10. Questions for the owner

**Settled enough to plan?** Yes for the story mode's own tasks. The day loop (posts and upgrades,
two classes, initiation, crew moves, veterans), the economy (free people, $300, rooms, buyers,
favour, doom, modes and their price), the opening, the cult thread, the kidnapper, losing and the
endings are decided, and so is Skirmish (D-64). What remains: crew sizes of the
Searchlight and occult towers (Q2), veterans and occultists across tower kinds (Q3), when the cast
leave the crew (Q4), the first occult post's scene (Q5), whether the letter writer is crew (Q6)
and how the Yith ending is unlocked (Q7). Q2-Q7 can be cut with the recommended default and
changed later (data values or one scene each). Nothing here blocks cutting tasks.

Most blocking first. Each line: the question in plain words, the options, the recommendation
first.

- ~~Q1. Skirmish~~ DECIDED D-64.
- Q2. How many people the Searchlight and the occult towers need (today they need none): occult
  towers 2 occultists, Searchlight 1 (rec.) / every tower 2 (Coast battery 3) / occult towers 1
  occultist, Searchlight 1.
- Q3. A veteran moved to a tower of another kind (a rifleman veteran made a harpooner): keeps the
  full +50 %, and occultists stay out of mundane towers (rec.) / keeps half the bonus outside his
  own kind / starts his 3 nights again; and separately, may an occultist stand in a mundane tower
  as ordinary crew.
- Q4. When the professor and the assistant leave the crew: both at the dawn of day 4, replaced by
  2 extra townsfolk that dawn (rec.) / they stay crew all campaign, a capture leaves a hole / the
  player takes them off whenever, the assistant goes to town only on days off crew.
- Q5. The story scene of the first occult post: when the first occult room is built, the professor
  initiates two volunteers who stand as the first occult post (rec.) / two cultists defect at the
  reveal / a visiting librarian initiates the first two.
- Q6. The letter writer (a townsman from day 2): a named lodger who is not crew and flees at the
  reveal (rec.) / one of the player's own crew who leaves his tower at the reveal / crew, but
  replaced by a free townsman at the reveal.
- Q7. The Yith ending (the professor, maybe everyone saved, leave in Yith bodies): a fourth final
  choice open at the Yith's top favour, everyone leaves in its better version, only the professor
  in its worse (rec.) / the better version of "burn the notes" with high Yith favour / a fourth
  choice open to all who met the Yith.

## 11. Implementation tasks

Approved by the owner on 2026-12-27 (D-67). Each task's description and acceptance criteria are in
the tracker; open questions Q2-Q7 are built with the defaults of §10 and can change later.

| task | title |
|---|---|
| LT-262 | Ruleset switch (classic / story_rules) |
| LT-263 | Two people classes, crew for every tower, base people stream |
| LT-264 | Outposts, the only way to a tower |
| LT-265 | Crew moves, sleeping towers, veterans |
| LT-266 | Beam modes and dusk switching |
| LT-267 | Core rooms and imprinted wing rooms, occult initiation |
| LT-268 | Relic ammo, bait and doom |
| LT-269 | Pin LT-211 rule tests to the classic ruleset |
| LT-270 | Bot plays the new rules |
| LT-271 | New Skirmish becomes the default game |
| LT-272 | Lab: run both rulesets and re-baseline Skirmish |
| LT-273 | Mode menu and the 20-night campaign shell |
| LT-274 | Dawn autosave, act saves and retry from the last dawn |
| LT-275 | Story scene system, scripted days and event visitors |
| LT-276 | Comic opening (wave 0) |
| LT-277 | Three buyers, favour, mode gifts and relic-use teaching |
| LT-278 | Favour tiers 2-3, arrival schedule and buyer bonuses |
| LT-279 | Hidden waves and scouting |
| LT-280 | Letter-writer thread: assistant trips, clues, reveal |
| LT-281 | Kidnapper enemy and wounds |
| LT-282 | Finale and endings |
| LT-283 | Lab: bot plays the campaign and reaches every trigger |

Suggested batches: (1) foundations, game unchanged for the player: LT-262, LT-263, LT-264,
LT-265, LT-269; (2) new Skirmish: LT-266, LT-267, LT-268, LT-270, LT-271, LT-272; (3) story core:
LT-273, LT-274, LT-275, LT-277; (4) story content: LT-276, LT-278..LT-283 (LT-276 and LT-281 wait on
art). Follow-up once the owner picks LT-272's numbers: remove the classic ruleset.
