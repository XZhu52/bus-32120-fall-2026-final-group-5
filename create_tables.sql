/* =====================================================================
   BUS 32120 Final Project: create the five tables
   Group 5

   Run this file once, before final_queries.sql. It creates empty tables
   with the right column types. Then load each CSV file from appendix/data/ into
   the table with the same name (see README.md).
   ===================================================================== */

CREATE OR REPLACE TABLE GAMES (
    appid            INTEGER,
    name             VARCHAR,
    release_date     DATE,
    is_free          BOOLEAN,
    price_usd        FLOAT,
    dlc_count        INTEGER,
    has_multiplayer  BOOLEAN,
    has_workshop     BOOLEAN,
    genres           VARCHAR
);

CREATE OR REPLACE TABLE GAME_GENRES (
    appid  INTEGER,
    genre  VARCHAR
);

CREATE OR REPLACE TABLE GAME_TAGS (
    appid     INTEGER,
    tag       VARCHAR,
    votes     INTEGER,
    tag_rank  INTEGER
);

CREATE OR REPLACE TABLE MONTHLY_PLAYERS (
    appid         INTEGER,
    month         DATE,
    avg_players   FLOAT,
    peak_players  INTEGER
);

CREATE OR REPLACE TABLE ANNOUNCEMENTS (
    appid  INTEGER,
    date   DATE,
    title  VARCHAR
);
