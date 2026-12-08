# Will It Still Be Played? A Six-Month Early Warning for Steam Games

BUS 32120 Data Analysis with Python and SQL · Final Project · Group 5

Studios deciding whether to keep a team on a game, and creators, guide writers and mod makers deciding
whether to put months of work into one, all want to know the same thing: will this game still be
played in a few years? This project uses the monthly player history of 408 well-known Steam games to
answer two questions. What do the games that stay popular for three years have in common? And
what pattern does player retention follow over time, and what can we learn from it?

## For grading

| Required item | File |
| --- | --- |
| Final, polished Python notebook (introduction, EDA, models, conclusion) | `final_report.ipynb` |
| SQL queries, separate from the Python (13 queries, each commented) | `final_queries.sql` |
| Presentation deck | `final_presentation.pdf` |
| Appendix (optional) | the `appendix/` folder |

## Files

```
final_report.ipynb        the final report
final_queries.sql         all 13 SQL queries
create_tables.sql         run once before final_queries.sql
final_presentation.pdf    the presentation slides
appendix/
    appendix.ipynb        two approaches we tried and dropped
    data_collection.ipynb downloads all the data
    final_game_list.csv   the 500 games we started with
    data/                 the CSV files used by the notebooks and the SQL
```

| File | What it is |
| --- | --- |
| `final_report.ipynb` | The final report: introduction, data checks, analysis, two models, conclusion |
| `final_queries.sql` | All 13 SQL queries, each commented with what it does, how, why, and its output |
| `create_tables.sql` | Creates the five tables in Snowflake. It sits next to `final_queries.sql` because the queries need these tables: run it once, load the CSV files, then run the queries |
| `final_presentation.pdf` | The slides used for the in-class presentation |
| `appendix/appendix.ipynb` | Two approaches we tried and dropped, with the reasons |
| `appendix/data_collection.ipynb` | Downloads all the data and saves it to `appendix/data/` (takes about 50 minutes) |
| `appendix/final_game_list.csv` | All 500 games we started with: whether each is in the final sample, why not if excluded, and its type |
| `appendix/data/` | The CSV files used by the notebooks and the SQL |

## Data sources

| Source | Files | One row per |
| --- | --- | --- |
| [SteamCharts](https://steamcharts.com) | `monthly_players.csv` | game and month |
| Steam store API | `games.csv`, `game_genres.csv` | game; game and genre |
| [SteamSpy](https://steamspy.com) | `game_tags.csv` (and the list of the 500 most-owned games) | game and player-voted tag |
| Steam news API | `announcements.csv` | official announcement |
| Steam review histogram | `monthly_reviews.csv` (appendix only) | game and month |

All data was collected by our own API and web requests in `appendix/data_collection.ipynb`; no
ready-made dataset was used. The CSV files in `appendix/data/` are a saved copy of those results from 3 December 2026,
kept so the report and the SQL always use the same data (months up to November 2026 are complete).

## How to run

1. **Python.** Open `final_report.ipynb` and `appendix/appendix.ipynb` and run all cells. Both read
   the CSV files in `appendix/data/`, so there is no need to run `appendix/data_collection.ipynb`
   again. Keep the folder layout as it is, because the notebooks find the data by these paths. Libraries: pandas,
   numpy, matplotlib, seaborn, scikit-learn (plus requests and beautifulsoup4 for data collection).
2. **SQL (Snowflake).** In a Snowsight worksheet, choose a database and schema, then:
   * run `create_tables.sql` once. It creates the five empty tables with the right column types;
   * load each CSV file in `appendix/data/` into the table with the same name (`games.csv` into `GAMES`,
     and so on), with the first line read as the header and fields optionally enclosed by double
     quotes;
   * open `final_queries.sql` and run all queries in order. Q3, Q4 and Q7 create views that later
     queries use.

## Use of generative AI

We used Claude (Anthropic) to help write and debug code and to edit the wording. We checked every
result against the data, and the SQL results against the Python results.
