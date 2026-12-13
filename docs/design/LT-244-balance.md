# LT-244: balance of the town walkers (S18, measure)

## Summary (по-русски)

Мы проверили, делают ли «ходоки из города» (враги, которые идут по улицам Иннсмута до выхода на поле) игру тяжелее. Сравнили 5 значений длины пути на карте-косе (0 клеток = как в релизе 0.25.0, 1, 2, 3 = то, что сейчас в коде, 4 = потолок) и 3 значения (0, 3, 4) на карте с двумя фронтами; 4 стратегии бота, по 20 партий на каждую (3 из 32 наборов взяты из первого, прерванного запуска).

Итог: **ходьба по городу почти ничего не меняет в сложности.** Бот проигрывает 20 из 20 партий в любой арке, и на косе, и на двух фронтах, поэтому «проигрыши из 20» ничего не измеряют (шкала упёрлась в потолок). Показатель, который не упирается, дойденная волна, почти не сдвинулся: на косе в среднем 17.4 (без ходьбы), 17.5 (1, 2, 3 клетки), 17.6 (4 клетки); на двух фронтах 6.4 (без ходьбы), 6.5 (3 и 4 клетки). Разница 0.1-0.2 волны, то есть в пределах шума. Здоровье маяка в конце всегда 0 (все партии проиграны), поэтому как мера оно тоже не помогает. Игра с ходоками не стала ни заметно труднее, ни легче.

Побочное замечание: сама карта-коса для этих ботов уже очень трудная (проигрыш около 17-18-й волны), а карта с двумя фронтами проигрывается на 5-7-й волне во всех арках. Это не про ходоков и в LT-244 не менялось.

Рекомендация: оставить 3 клетки (уже в коде). Ни 0, ни 1, ни 4 не лучше по сложности, значит выбирать можно по виду и ощущению. Окончательное число выбирает владелец.

## Method

Balance lab (`tools/balance/balance.py` functions, driven by a small wrapper: one pool of 5 Godot processes, one launch). Variants `lt244_spit_w{0..4}` patch `waves.json` of the shipped spit map with `town_walk_cells`; `lt244_tf_w{0,3,4}` do the same on `two_front_s1` (map.json plus waves.json). Ladder 0/1/2/3/4 (1 -> 2 -> 4 doubles; 3 is the shipped value). Strategies: mundane, demolition, light, occult; 20 seeds each. Commit `6b21256` plus these lab files.

Reused from the earlier interrupted run (load ~350, ~3100 s each): spit w0/mundane, w1/mundane, w0/demolition. The other 29 jobs ran in this launch: wall 3573 s, `uptime` at start `13:43 load averages: 10.83 66.71 127.19`, at end `14:43 load averages: 8.71 30.03 37.92`. s/run fell from 95 (w0, includes the loaded reused jobs) to 38 for later arms with user/real 0.34 -> 0.70: that is machine load, not the arm.

Full lab report with every table: `.data/lovecraft-td/LT-244/report.md` (outside the repo).

## Results

Every row: 0 wins, 20 losses, no timeouts. Wave reached = mean wave a run ended in. Lighthouse HP left is 0.0 in every row (saturated, like losses/20).

| map | arm (town_walk_cells) | strategy | losses/20 | mean wave reached | lighthouse HP left (mean) |
|---|---|---|---|---|---|
| spit | 0 (release) | mundane | 20 | 17.6 | 0.0 |
| spit | 0 (release) | demolition | 20 | 17.9 | 0.0 |
| spit | 0 (release) | light | 20 | 17.1 | 0.0 |
| spit | 0 (release) | occult | 20 | 17.0 | 0.0 |
| spit | 1 | mundane | 20 | 17.6 | 0.0 |
| spit | 1 | demolition | 20 | 17.9 | 0.0 |
| spit | 1 | light | 20 | 17.3 | 0.0 |
| spit | 1 | occult | 20 | 16.9 | 0.0 |
| spit | 2 | mundane | 20 | 17.8 | 0.0 |
| spit | 2 | demolition | 20 | 18.1 | 0.0 |
| spit | 2 | light | 20 | 17.3 | 0.0 |
| spit | 2 | occult | 20 | 16.9 | 0.0 |
| spit | 3 (shipped) | mundane | 20 | 17.8 | 0.0 |
| spit | 3 (shipped) | demolition | 20 | 18.1 | 0.0 |
| spit | 3 (shipped) | light | 20 | 17.4 | 0.0 |
| spit | 3 (shipped) | occult | 20 | 16.9 | 0.0 |
| spit | 4 (cap) | mundane | 20 | 17.9 | 0.0 |
| spit | 4 (cap) | demolition | 20 | 18.0 | 0.0 |
| spit | 4 (cap) | light | 20 | 17.6 | 0.0 |
| spit | 4 (cap) | occult | 20 | 17.0 | 0.0 |
| two-front | 0 (release) | mundane | 20 | 6.4 | 0.0 |
| two-front | 0 (release) | demolition | 20 | 6.2 | 0.0 |
| two-front | 0 (release) | light | 20 | 6.2 | 0.0 |
| two-front | 0 (release) | occult | 20 | 6.9 | 0.0 |
| two-front | 3 (shipped) | mundane | 20 | 6.3 | 0.0 |
| two-front | 3 (shipped) | demolition | 20 | 6.3 | 0.0 |
| two-front | 3 (shipped) | light | 20 | 6.4 | 0.0 |
| two-front | 3 (shipped) | occult | 20 | 7.0 | 0.0 |
| two-front | 4 (cap) | mundane | 20 | 6.2 | 0.0 |
| two-front | 4 (cap) | demolition | 20 | 6.3 | 0.0 |
| two-front | 4 (cap) | light | 20 | 6.5 | 0.0 |
| two-front | 4 (cap) | occult | 20 | 7.0 | 0.0 |

Mean over the four strategies, wave reached: spit 17.4 / 17.5 / 17.5 / 17.5 / 17.6 for arms 0 / 1 / 2 / 3 / 4; two-front 6.4 (0) / 6.5 (3) / 6.5 (4).

The town walker is not a target and does not count for the wave, so it adds no pressure by itself; the lab sees the same wave reached with and without it. The two-front map is lost around wave 5-7 by every strategy, a floor independent of the arm.

## Recommendation

Keep `town_walk_cells = 3` (shipped). No arm differs from release behaviour beyond noise (about +-0.3 wave), so the value is a look-and-feel choice, not a difficulty lever. The owner picks the shipped number.
