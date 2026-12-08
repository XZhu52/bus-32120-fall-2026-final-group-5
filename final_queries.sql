/* =====================================================================
   BUS 32120 Final Project: SQL queries
   Will it still be played? A six-month early warning for Steam games
   Group 5

   Tables (each loaded from the CSV file of the same name in appendix/data/).
   We made these CSV files ourselves: appendix/data_collection.ipynb downloads
   the data from the Steam store API, the Steam news API, SteamSpy and
   SteamCharts, and saves the results as CSV. No ready-made dataset
   was used.
     GAMES            one row per game: release date, price, DLC count,
                      multiplayer and Workshop flags, Steam genres
     GAME_GENRES      one row per game and official Steam genre
     GAME_TAGS        one row per game and player-voted tag, with its rank
     MONTHLY_PLAYERS  one row per game and month: average and peak
                      concurrent players, from SteamCharts
     ANNOUNCEMENTS    one row per official Steam announcement

   Rules used everywhere, so the SQL matches the Python notebook:
     * A game's launch month is its first month with 50 or more average
       players. Earlier months are pre-release tests.
     * Launch players       = average players in months 1-3 after launch.
     * Six-month retention  = average players in months 4-6 / launch players.
     * Year-3 retention     = average players in months 25-36 / launch players.
     * Retention compares player counts only. 0.50 means half as many
       players as at launch, not that half of the first players stayed.
     * Months between two dates are counted as
       (year difference) * 12 + (month difference).
     * Groups are compared by their MEDIAN, not their average, because a
       few games grew enormously and pull the average up (see Q5).
   ===================================================================== */


/* ---------------------------------------------------------------------
   Q1. How much data do we have?
   What: row counts and number of games in each table.
   How:  one COUNT per table, stacked with UNION ALL.
   Why:  a first check that every table loaded completely.
   Output: every table loaded. GAMES 500 rows (500 games), GAME_GENRES
           1,418 (498), GAME_TAGS 9,985 (500), MONTHLY_PLAYERS 53,360 (496),
           ANNOUNCEMENTS 104,576 (497). Four games have no SteamCharts data.
   --------------------------------------------------------------------- */
SELECT 'GAMES' AS table_name, COUNT(*) AS row_count, COUNT(DISTINCT appid) AS game_count FROM GAMES
UNION ALL
SELECT 'GAME_GENRES', COUNT(*), COUNT(DISTINCT appid) FROM GAME_GENRES
UNION ALL
SELECT 'GAME_TAGS', COUNT(*), COUNT(DISTINCT appid) FROM GAME_TAGS
UNION ALL
SELECT 'MONTHLY_PLAYERS', COUNT(*), COUNT(DISTINCT appid) FROM MONTHLY_PLAYERS
UNION ALL
SELECT 'ANNOUNCEMENTS', COUNT(*), COUNT(DISTINCT appid) FROM ANNOUNCEMENTS;


/* ---------------------------------------------------------------------
   Q2. Can we see each game's real launch in the SteamCharts data?
   What: compares each game's store release date with its launch month
         on SteamCharts, and sorts games into groups.
   How:  the first WITH step finds each game's first recorded month and
         launch month. The second joins it to GAMES, measures the gap in
         months and labels each game with CASE. The final SELECT counts
         the games in each group.
   Why:  our retention numbers only make sense if month 1 really is the
         first month people could play. Two groups fail this test and are
         dropped: games already on Steam when SteamCharts began recording
         (July 2012), and games with almost no players for months after
         release. Early Access games are kept: their store date is the
         later "1.0" release, so we count from the Early Access start.
   Output:
           tracking_check                               games
           launch matches release date                    354
           launch is the Early Access or beta start       101
           already on Steam when SteamCharts began         34
           almost no players for months after release       7
         (The four games with no player data drop out of the join.)
   --------------------------------------------------------------------- */
WITH launch AS (
    SELECT
        appid,
        MIN(month) AS first_recorded,
        MIN(CASE WHEN avg_players >= 50 THEN month END) AS launch_month
    FROM MONTHLY_PLAYERS
    GROUP BY appid
),
labelled AS (
    SELECT
        g.appid,
        CASE
            WHEN g.release_date IS NULL OR l.launch_month IS NULL THEN 'no release date or no player data'
            WHEN l.first_recorded = '2012-07-01' THEN 'already on Steam when SteamCharts began'
            WHEN (YEAR(l.launch_month) - YEAR(g.release_date)) * 12
                 + (MONTH(l.launch_month) - MONTH(g.release_date)) > 6 THEN 'almost no players for months after release'
            WHEN (YEAR(l.launch_month) - YEAR(g.release_date)) * 12
                 + (MONTH(l.launch_month) - MONTH(g.release_date)) < -6 THEN 'launch is the Early Access or beta start'
            ELSE 'launch matches release date'
        END AS tracking_check
    FROM GAMES g
    JOIN launch l ON g.appid = l.appid
)
SELECT tracking_check, COUNT(*) AS games
FROM labelled
GROUP BY tracking_check
ORDER BY games DESC;


/* ---------------------------------------------------------------------
   Q3. One row per game and month, counted from launch.
   What: a view that adds "months since launch" to every month of
         player data, for the games that pass the Q2 check.
   How:  two window functions, MIN(...) OVER (PARTITION BY appid), find
         each game's launch month and first recorded month without
         collapsing the rows. The view joins GAMES for the release date
         and uses a subquery on GAME_GENRES to drop software (Wallpaper
         Engine, Blender and others are listed as games on Steam).
   Why:  every later query needs this month count.
   Output: a view, no rows returned.
   --------------------------------------------------------------------- */
CREATE OR REPLACE VIEW PLAYER_MONTHS AS
WITH tracked AS (
    SELECT
        appid,
        month,
        avg_players,
        MIN(CASE WHEN avg_players >= 50 THEN month END) OVER (PARTITION BY appid) AS launch_month,
        MIN(month) OVER (PARTITION BY appid) AS first_recorded
    FROM MONTHLY_PLAYERS
)
SELECT
    t.appid,
    t.month,
    t.avg_players,
    (YEAR(t.month) - YEAR(t.launch_month)) * 12
        + (MONTH(t.month) - MONTH(t.launch_month)) AS months_since_launch
FROM tracked t
JOIN GAMES g ON g.appid = t.appid
WHERE t.month >= t.launch_month
  AND t.first_recorded > '2012-07-01'
  AND (YEAR(t.launch_month) - YEAR(g.release_date)) * 12
      + (MONTH(t.launch_month) - MONTH(g.release_date)) <= 6
  AND g.appid NOT IN (
        SELECT appid FROM GAME_GENRES
        WHERE genre IN ('Utilities', 'Animation & Modeling', 'Design & Illustration',
                        'Video Production', 'Photo Editing', 'Software Training', 'Audio Production'));


/* ---------------------------------------------------------------------
   Q4. Retention numbers for every game.
   What: a view with one row per game: launch players, six-month
         retention and year-3 retention.
   How:  GROUP BY appid with AVG(CASE ...) picks out the months we need.
         HAVING keeps only games with at least three years of data.
   Why:  this is the table the rest of the analysis (and the Python
         model) is built on.
   Output: a view, no rows returned. Q5 summarises it.
   --------------------------------------------------------------------- */
CREATE OR REPLACE VIEW GAME_RETENTION AS
SELECT
    appid,
    AVG(CASE WHEN months_since_launch BETWEEN 0 AND 2 THEN avg_players END) AS launch_players,
    AVG(CASE WHEN months_since_launch BETWEEN 3 AND 5 THEN avg_players END)
        / AVG(CASE WHEN months_since_launch BETWEEN 0 AND 2 THEN avg_players END) AS six_month_retention,
    AVG(CASE WHEN months_since_launch BETWEEN 24 AND 35 THEN avg_players END)
        / AVG(CASE WHEN months_since_launch BETWEEN 0 AND 2 THEN avg_players END) AS year3_retention
FROM PLAYER_MONTHS
GROUP BY appid
HAVING MAX(months_since_launch) >= 35;


/* ---------------------------------------------------------------------
   Q5. What does a typical game look like three years in?
   What: number of games, the average and the median retention, the
         smallest and largest values, and the share of games that are
         bigger in year 3 than at launch.
   How:  plain aggregates over the GAME_RETENTION view. AVG of a CASE
         that is 1 or 0 gives a share.
   Why:  sets the baseline that later comparisons are measured against,
         and shows how extreme the outliers are. The average is far above
         the median, so later queries compare medians.
   Output:
           games  avg_six_month  median_six_month  avg_year3  median_year3
             408           1.15              0.50       2.41          0.53
           min_year3  max_year3  share_bigger_than_at_launch
               0.004       80.8                         0.32
         The median game has about half its launch player count. A third of
         games are bigger in year 3 than at launch, and the maximum (80.8,
         Wolcen: Lords of Mayhem) is a real game that started very small.
   --------------------------------------------------------------------- */
SELECT
    COUNT(*)                                AS games,
    ROUND(AVG(six_month_retention), 2)      AS avg_six_month,
    ROUND(MEDIAN(six_month_retention), 2)   AS median_six_month,
    ROUND(AVG(year3_retention), 2)          AS avg_year3,
    ROUND(MEDIAN(year3_retention), 2)       AS median_year3,
    ROUND(MIN(year3_retention), 3)          AS min_year3,
    ROUND(MAX(year3_retention), 1)          AS max_year3,
    ROUND(AVG(CASE WHEN year3_retention >= 1 THEN 1 ELSE 0 END), 2) AS share_bigger_than_at_launch
FROM GAME_RETENTION;


/* ---------------------------------------------------------------------
   Q6. The typical player curve.
   What: for each month since launch (1 to 36), the median game's
         players as a share of its launch player count.
   How:  a window function, AVG(...) OVER (PARTITION BY appid), puts each
         game's launch average on every one of its rows, so each month
         can be divided by it. The outer query takes the median per month.
   Why:  shows when games lose most of their players. Chart 1 in the
         notebook draws the same curve.
   Output (36 rows, selected months):
           month 1: 1.45   month 2: 0.88   month 3: 0.61   month 4: 0.51
           month 6: 0.47   month 12: 0.48  month 24: 0.47  month 36: 0.50
         Most of the loss happens in the first six months; after that the
         curve is almost flat.
   --------------------------------------------------------------------- */
SELECT
    months_since_launch + 1 AS month_after_launch,
    ROUND(MEDIAN(avg_players / launch_players), 2) AS median_share_of_launch
FROM (
    SELECT
        p.appid,
        p.months_since_launch,
        p.avg_players,
        AVG(CASE WHEN p.months_since_launch BETWEEN 0 AND 2 THEN p.avg_players END)
            OVER (PARTITION BY p.appid) AS launch_players
    FROM PLAYER_MONTHS p
    WHERE p.appid IN (SELECT appid FROM GAME_RETENTION)
) curve
WHERE months_since_launch <= 35
GROUP BY months_since_launch
ORDER BY months_since_launch;


/* ---------------------------------------------------------------------
   Q7. Sort every game into a type from its player-voted tags.
   What: a view with one row per game and its type of play.
   How:  each of a game's five most-voted tags gets a number from a
         CASE list (1 = competitive multiplayer ... 7 = story &
         single-player). GROUP BY appid with MIN keeps the first type in
         that order. A LEFT JOIN from GAMES keeps every game; games with
         no matching tag become 'other'.
   Why:  Steam's official genres are too broad (PUBG is "Massively
         Multiplayer" but Rainbow Six Siege is not). The tags show how
         players describe the game. The rule is the same as in Python.
   Output: a view, no rows returned. Q8 summarises it.
   --------------------------------------------------------------------- */
CREATE OR REPLACE VIEW GAME_TYPES AS
WITH ranked_tags AS (
    SELECT
        appid,
        CASE
            WHEN tag IN ('Battle Royale', 'MOBA', 'PvP', 'e-sports', 'Competitive', 'Hero Shooter',
                         'Arena Shooter', 'Fighting', '2D Fighter', '3D Fighter', 'Team-Based',
                         'Extraction Shooter') THEN 1
            WHEN tag IN ('MMORPG', 'MMO') THEN 2
            WHEN tag IN ('FPS', 'Shooter', 'Third-Person Shooter', 'Looter Shooter', 'Boomer Shooter') THEN 3
            WHEN tag IN ('Simulation', 'Strategy', 'Management', 'City Builder', 'Grand Strategy',
                         'Turn-Based Strategy', 'RTS', 'Real Time Tactics', 'Automation', 'Colony Sim',
                         'Farming Sim', 'Life Sim', 'Tower Defense', 'Card Game', 'Racing', 'Driving',
                         'Sports', '4X', 'Economy', 'Flight', 'Space Sim') THEN 4
            WHEN tag IN ('Survival', 'Open World Survival Craft', 'Sandbox', 'Crafting', 'Base-Building',
                         'Building') THEN 5
            WHEN tag IN ('Co-op', 'Online Co-Op', 'Local Co-Op', 'Party Game', 'Local Multiplayer', 'Party') THEN 6
            WHEN tag IN ('Story Rich', 'RPG', 'Action RPG', 'Souls-like', 'Choices Matter', 'Adventure',
                         'Horror', 'Psychological Horror', 'Survival Horror', 'Action-Adventure',
                         'Platformer', 'Metroidvania', 'Visual Novel', 'JRPG', 'CRPG', 'Singleplayer',
                         'Open World', 'Rogue-like', 'Roguelite', 'Action Roguelike', 'Hack and Slash',
                         'Stealth') THEN 7
        END AS type_order
    FROM GAME_TAGS
    WHERE tag_rank <= 5
)
SELECT
    g.appid,
    CASE MIN(t.type_order)
        WHEN 1 THEN 'competitive multiplayer'
        WHEN 2 THEN 'MMO'
        WHEN 3 THEN 'shooter'
        WHEN 4 THEN 'simulation & strategy'
        WHEN 5 THEN 'survival & sandbox'
        WHEN 6 THEN 'co-op & party'
        WHEN 7 THEN 'story & single-player'
        ELSE 'other'
    END AS play_type
FROM GAMES g
LEFT JOIN ranked_tags t ON t.appid = g.appid
GROUP BY g.appid;


/* ---------------------------------------------------------------------
   Q8. Which types of game stay popular?
   What: number of games and median retention for each type of play.
   How:  joins GAME_TYPES to GAME_RETENTION and groups by type.
   Why:  answers the first half of our question. The notebook uses this
         ranking to choose the two types highlighted in Chart 1, and
         Chart 2 shows the same numbers.
   Output:
           play_type                games  median_six_month  median_year3
           story & single-player      114              0.34          0.31
           other                       18              0.63          0.40
           shooter                     60              0.40          0.40
           MMO                         13              0.63          0.48
           co-op & party               37              0.51          0.56
           competitive multiplayer     36              0.80          0.80
           survival & sandbox          37              0.46          0.80
           simulation & strategy       93              0.62          0.84
         Simulation & strategy games hold their player count best and
         story-driven games the worst.
   --------------------------------------------------------------------- */
SELECT
    t.play_type,
    COUNT(*) AS games,
    ROUND(MEDIAN(r.six_month_retention), 2) AS median_six_month,
    ROUND(MEDIAN(r.year3_retention), 2)     AS median_year3
FROM GAME_RETENTION r
JOIN GAME_TYPES t ON t.appid = r.appid
GROUP BY t.play_type
ORDER BY median_year3;


/* ---------------------------------------------------------------------
   Q9. Type of play and multiplayer together, with subtotals.
   What: median year-3 retention for each mix of type and multiplayer,
         plus a subtotal per type and a grand total.
   How:  the WITH step joins GAMES and GAME_TYPES to GAME_RETENTION and
         turns the multiplayer flag into a label. GROUP BY ROLLUP adds
         the subtotal rows, and COALESCE names them ('all games',
         'all types') instead of leaving them empty.
   Why:  checks whether multiplayer still matters once we know the type,
         for example among story-driven games.
   Output (median year-3 retention, with number of games):
           type of play             single-player  multiplayer  all games
           story & single-player    0.27 (84)      0.49 (30)    0.31
           shooter                  0.58 (12)      0.35 (48)    0.40
           simulation & strategy    0.50 (33)      1.14 (60)    0.84
           survival & sandbox       2.73 (9)       0.74 (28)    0.80
           other                    0.25 (7)       0.44 (11)    0.40
           MMO, co-op & party and competitive multiplayer games are all
           multiplayer (0.48, 0.56, 0.80). All types: 0.53 (408 games).
         Multiplayer helps story-driven and simulation games, but not
         shooters, where single-player games such as DOOM do better.
   --------------------------------------------------------------------- */
WITH labelled AS (
    SELECT
        t.play_type,
        CASE WHEN g.has_multiplayer = TRUE THEN 'multiplayer' ELSE 'single-player' END AS player_mode,
        r.year3_retention
    FROM GAME_RETENTION r
    JOIN GAMES g ON g.appid = r.appid
    JOIN GAME_TYPES t ON t.appid = r.appid
)
SELECT
    COALESCE(play_type, 'all types')   AS type_of_play,
    COALESCE(player_mode, 'all games') AS mode,
    COUNT(*)                           AS games,
    ROUND(MEDIAN(year3_retention), 2) AS median_year3
FROM labelled
GROUP BY ROLLUP (play_type, player_mode)
ORDER BY play_type, player_mode;


/* ---------------------------------------------------------------------
   Q10. Does staying in active development go with staying popular?
   What: median year-3 retention for games that did and did not post an
         update or patch announcement in the last 12 months
         (December 2025 to November 2026).
   How:  a subquery inside CASE WHEN ... IN builds the list of recently
         updated games from ANNOUNCEMENTS. LOWER(title) LIKE '%update%'
         finds the word in any capitalisation.
   Why:  tests the first operating action on our list. This is an
         association only: studios also keep updating games that still
         have players.
   Output:
           update_status               games  median_year3
           updated in last 12 months     203          0.79
           no recent update              205          0.35
   --------------------------------------------------------------------- */
WITH labelled AS (
    SELECT
        r.year3_retention,
        CASE WHEN r.appid IN (
                SELECT appid
                FROM ANNOUNCEMENTS
                WHERE date >= '2025-12-01'
                  AND (LOWER(title) LIKE '%update%'
                       OR LOWER(title) LIKE '%patch%'
                       OR LOWER(title) LIKE '%hotfix%'
                       OR LOWER(title) LIKE '%season%'
                       OR LOWER(title) LIKE '%expansion%')
             ) THEN 'updated in last 12 months'
             ELSE 'no recent update'
        END AS update_status
    FROM GAME_RETENTION r
)
SELECT
    update_status,
    COUNT(*) AS games,
    ROUND(MEDIAN(year3_retention), 2) AS median_year3
FROM labelled
GROUP BY update_status
ORDER BY update_status DESC;


/* ---------------------------------------------------------------------
   Q11. Do Workshop support and DLC go with staying popular?
   What: median year-3 retention by Workshop support and by whether the
         game sells any DLC, with subtotals.
   How:  the WITH step joins GAMES and turns both flags into labels.
         GROUP BY ROLLUP gives each combination, a subtotal per Workshop
         group and a total; COALESCE names the subtotal rows.
   Why:  tests the next two operating actions on our list.
   Output:
           workshop_support  dlc_sales   games  median_year3
           Workshop          no DLC          8          0.50
           Workshop          sells DLC      78          0.75
           Workshop          all games      86          0.70
           no Workshop       no DLC         92          0.45
           no Workshop       sells DLC     230          0.50
           no Workshop       all games     322          0.48
           all games         all games     408          0.53
         Workshop games do better; DLC on its own makes only a
         small difference.
   --------------------------------------------------------------------- */
WITH labelled AS (
    SELECT
        CASE WHEN g.has_workshop = TRUE THEN 'Workshop' ELSE 'no Workshop' END AS workshop,
        CASE WHEN g.dlc_count > 0 THEN 'sells DLC' ELSE 'no DLC' END        AS dlc,
        r.year3_retention
    FROM GAME_RETENTION r
    JOIN GAMES g ON g.appid = r.appid
)
SELECT
    COALESCE(workshop, 'all games') AS workshop_support,
    COALESCE(dlc, 'all games')      AS dlc_sales,
    COUNT(*)                        AS games,
    ROUND(MEDIAN(year3_retention), 2) AS median_year3
FROM labelled
GROUP BY ROLLUP (workshop, dlc)
ORDER BY workshop, dlc;


/* ---------------------------------------------------------------------
   Q12. The six-month early warning.
   What: splits games into four equal groups by six-month retention and
         shows how each group looks in year 3.
   How:  NTILE(4) is a window function that assigns the quartile; the
         outer query takes the median year-3 retention per quartile.
   Why:  this is the main idea of the project in one table: if the first
         six months go badly, year 3 usually does too. The Python models
         test the same idea.
   Output:
           six_month_quartile  games  six_month_from  six_month_to  median_year3
           1                     102            0.06          0.28          0.19
           2                     102            0.28          0.50          0.39
           3                     102            0.50          0.86          0.76
           4                     102            0.87        189.94          2.14
         The median game in the lowest quarter has 0.19 of its launch
         player count in year 3; in the highest quarter it has 2.14 times as many.
   --------------------------------------------------------------------- */
SELECT
    six_month_quartile,
    COUNT(*)                                AS games,
    ROUND(MIN(six_month_retention), 2)      AS six_month_from,
    ROUND(MAX(six_month_retention), 2)      AS six_month_to,
    ROUND(MEDIAN(year3_retention), 2) AS median_year3
FROM (
    SELECT
        appid,
        six_month_retention,
        year3_retention,
        NTILE(4) OVER (ORDER BY six_month_retention) AS six_month_quartile
    FROM GAME_RETENTION
) q
GROUP BY six_month_quartile
ORDER BY six_month_quartile;


/* ---------------------------------------------------------------------
   Q13. Best and worst agers of each type.
   What: the game with the highest and the game with the lowest year-3
         retention in each type of play.
   How:  RANK() OVER (PARTITION BY play_type ...) ranks games inside each
         type, in both directions. A window result cannot be filtered in
         WHERE of the same query, so the ranking sits in a subquery and
         the outer WHERE keeps rank 1 of each.
   Why:  gives recognisable examples for the presentation, and a check
         that the extreme values are real games, not data errors.
   Output (best / worst year-3 retention in each type):
           competitive multiplayer   Brawlhalla 80.53 / Century: Age of Ashes 0.07
           MMO                       Albion Online 8.55 / Bless Unleashed 0.02
           shooter                   Insurgency 46.61 / BattleBit Remastered 0.01
           simulation & strategy     Bloons TD 6 30.82 / Dota Underlords 0.05
           survival & sandbox        People Playground 23.56 / Infestation: The New Z 0.09
           co-op & party             Human Fall Flat 30.75 / Remnant: From the Ashes 0.05
           story & single-player     Wolcen: Lords of Mayhem 80.76 / Mirror 2: Project X 0.00
           other                     Crossout Remastered 19.04 / ARMORED CORE VI 0.03
         All extremes are real games; the very high values come from games
         that launched small (often in Early Access) and grew later.
   --------------------------------------------------------------------- */
SELECT play_type, name, year3_retention
FROM (
    SELECT
        t.play_type,
        g.name,
        ROUND(r.year3_retention, 2) AS year3_retention,
        RANK() OVER (PARTITION BY t.play_type ORDER BY r.year3_retention DESC) AS best_rank,
        RANK() OVER (PARTITION BY t.play_type ORDER BY r.year3_retention ASC)  AS worst_rank
    FROM GAME_RETENTION r
    JOIN GAMES g ON g.appid = r.appid
    JOIN GAME_TYPES t ON t.appid = r.appid
) ranked
WHERE best_rank = 1 OR worst_rank = 1
ORDER BY play_type, year3_retention DESC;
