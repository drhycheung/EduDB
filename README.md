# EduDB

A minimal, server-side learning analytics demo for **INT4087 — Web Database
Applications for Data Analytics** (EdUHK), run entirely in Docker. One
`docker compose up` command starts the whole stack: the Flask app, PostgreSQL and
MongoDB — no Python install or manual database setup required. The whole
application is one Flask file with nine features (F1–F9). It uses PostgreSQL for
the facts, MongoDB for the teacher remarks, and DuckDB to read a columnar
Parquet copy of the attempts. DuckDB is an in-process analytical engine: feature
F9 uses it to answer the same question as the live dashboard, but from a file
instead of the running database, which shows the analytics (OLAP) half of the
course. It uses no JavaScript: every
number on the screen comes from a server-side SQL query (PostgreSQL for F1–F5
and F8, DuckDB for F9). The only non-SQL data is the teacher remarks in F7
(MongoDB) and the reading matches in F6 (a CSV file).

The goal is teaching: each function maps to one lesson, and the code is short
enough to print and read in class.

## Live demo (static preview)

A **live demo (static preview)** is published here:
<https://drhycheung.github.io/EduDB/>

That page shows fixed copies of the EduDB screens with synthetic data. It is a
rendered preview, **not the running application**: no database is connected and
the forms do not work there. The running application runs on your own computer
with Docker. Follow the steps below to start it. For the design rationale and how
the demo maps to the course, read [teaching-note.md](teaching-note.md).

## Features

| # | Screen | What it shows |
|---|--------|---------------|
| F1 | Dashboard | Correct-answer rate by question and by topic |
| F2 | Dashboard | (same screen) |
| F3 | Progress | Success rate per learner on each quiz — teacher sees all, learner sees only self |
| F4 | My attempts | A learner's own attempts; teacher sees everyone's |
| F5 | Sign in | Teacher / learner roles, one hash check |
| F6 | Search | Keyword and vector search over teaching notes (the retrieval stage of RAG) |
| F7 | Remarks | Teacher adds one remark per learner (MongoDB); learner reads only their own |
| F8 | Chart | Bar chart drawn with plain HTML, no script |
| F9 | Parquet | The same rate read from a Parquet file with DuckDB |

## System architecture

The diagram shows the parts of the running application. Everything except the
browser runs on your own computer.

```mermaid
flowchart TB
    UI["Browser<br/>localhost:5055"]
    Flask["Flask app (app.py)<br/>Jinja2 templates"]
    Duck["DuckDB<br/>in-process engine"]
    PG[("PostgreSQL 16<br/>seven tables")]
    Mongo[("MongoDB 7<br/>remarks collection")]
    CSV[("excerpts.csv<br/>reading excerpts")]
    PQ[("attempts.parquet<br/>attempt snapshot")]

    UI <-->|"HTTP / HTML"| Flask
    Flask -->|"psycopg"| PG
    Flask -->|"PyMongo"| Mongo
    Flask -->|"Python csv"| CSV
    Flask -->|"SQL"| Duck
    Duck -->|"file read"| PQ
```

PostgreSQL, MongoDB and the Flask app all run in Docker containers. The CSV and
Parquet files stay in the project folder inside the app container. DuckDB runs
inside the Python (Flask) process. `seed.py` runs automatically when the app
container starts: it creates the tables, loads the sample rows and remarks, and
writes the Parquet snapshot.

PostgreSQL answers the SQL questions in F1 to F5 and F8. MongoDB stores one
remark document per learner in F7. The CSV file supplies the reading excerpts
for F6. DuckDB reads the Parquet snapshot for F9. Flask returns complete HTML
pages, so the browser needs no script. The static preview on GitHub Pages uses
fixed HTML copies and connects to none of these parts.

## Database schema

The application stores its facts in seven relational tables in PostgreSQL. The
entity-relationship diagram below shows the tables and how they link.

```mermaid
erDiagram
    STUDENT ||--o{ ENROLMENT : "enrolls"
    COURSE  ||--o{ ENROLMENT : "offers"
    COURSE  ||--o{ QUIZ : "contains"
    QUIZ    ||--o{ QUESTION : "has"
    TOPIC   ||--o{ QUESTION : "classifies"
    STUDENT ||--o{ ATTEMPT : "answers"
    QUESTION ||--o{ ATTEMPT : "is answered by"

    STUDENT {
        int student_id PK
        string display_name
        string password_hash
        string password_salt
    }
    COURSE {
        int course_id PK
        string course_title
    }
    ENROLMENT {
        int student_id PK,FK
        int course_id PK,FK
    }
    TOPIC {
        int topic_id PK
        string topic_name
    }
    QUIZ {
        int quiz_id PK
        int course_id FK
        int quiz_week
    }
    QUESTION {
        int question_id PK
        int quiz_id FK
        int topic_id FK
        string question_text
    }
    ATTEMPT {
        int attempt_id PK
        int student_id FK
        int question_id FK
        boolean is_correct
        datetime attempted_at
    }
```

`Attempt.is_correct` is nullable. A `NULL` means the learner skipped the question;
it is not counted as a wrong answer (see [teaching-note.md](teaching-note.md),
section 2.1).

Teacher remarks are **not** in this relational schema. They live in a separate
MongoDB collection, one document per learner, and power feature F7 and the L06
NoSQL lesson. See [teaching-note.md](teaching-note.md), section 2.2.

## Before you start

Install this once. (It is free.) You do **not** need Python or Git installed;
everything runs inside containers.

- **Docker Desktop** — https://www.docker.com/products/docker-desktop/
  Check: `docker --version` (also `docker compose version`)
  After installing, **open Docker Desktop and wait until the whale icon in the
  menu bar stops moving** (the engine is ready). `docker compose up` fails with
  "Cannot connect to the Docker daemon" if Docker is not running.

On macOS, AirPlay Receiver can hold port 5000. We use port **5055** instead,
on every platform, so the instructions below are identical for macOS, Linux and
Windows. You do not need to change anything for AirPlay.

## Run locally (Docker)

Copy these three lines into a terminal. They contain no comments, so you can
paste them all at once and they run in order.

```bash
git clone https://github.com/drhycheung/EduDB.git
cd EduDB
docker compose up --build -d
```

Step by step: the first line downloads the project from GitHub, the second
enters the project folder, and the third builds the app image (if needed) and
starts all three containers — the Flask app, PostgreSQL and MongoDB. The app
container seeds the databases automatically before serving pages.

Then open http://localhost:5055 in your browser.

The first run builds the image and downloads the PostgreSQL and MongoDB images,
so it takes a few minutes. A later run is faster: `docker compose up -d` (no
`--build`) reuses the cached image.

For an explanation of what Docker, the `Dockerfile` and `docker-compose.yml`
actually do — and why students do not need Python installed — read
[docker-note.md](docker-note.md).

## Why port 5055?

Flask's default port is 5000. On macOS, the AirPlay Receiver service often
uses port 5000, which makes the local app fail to start. We use **5055** on
every platform so the steps are the same whether or not that conflict exists,
and whether you are on macOS or Windows.

## Stop the application

The whole application runs in three containers managed by `docker compose`:
**Flask app**, **PostgreSQL** and **MongoDB**.

When you are done, stop all of them:

```bash
docker compose down
```

This stops all three containers, but keeps the database data in Docker volumes
for next time. Closing Docker Desktop also stops everything (and it restarts
when you open Docker Desktop and run `docker compose up -d` again). To also
delete the stored data (a clean reset), add the volume flag:

```bash
docker compose down -v
```

## Remove images and pull again

Normally you reuse the images and data you already have. To delete the local
images and download them fresh, run two commands:

```bash
docker compose down -v --rmi all
docker compose up --build -d
```

What each part does:

- `down` stops and removes the containers.
- `-v` also deletes the database data volumes (a clean reset).
- `--rmi all` removes the images too — the app image and the PostgreSQL and
  MongoDB images.
- The following `up --build -d` rebuilds the app image and re-pulls PostgreSQL
  and MongoDB from Docker Hub.

If you only want to refresh the two database images (and keep your data), pull
them without removing anything:

```bash
docker compose pull
docker compose up -d
```

`docker compose pull` re-downloads the PostgreSQL and MongoDB images; it leaves
the app image and your data untouched.

## Sample accounts

The application has one teacher and six learners. The exact usernames and
passwords are shown on the **Sign in** screen of the running app (and on the
live preview's Sign in page), so you do not need to memorise them. Use the
teacher account to see the teacher views; use any learner account to see the
learner views.

## Project layout

```
EduDB/
  app.py            # the whole application (one file)
  schema.sql        # table definitions
  seed.py           # loads the synthetic data (runs inside the container)
  data/             # CSV data files and remarks.json (MongoDB seed)
  templates/        # Jinja2 HTML templates
  Dockerfile        # builds the Flask app image
  docker-compose.yml# starts the app, PostgreSQL and MongoDB
  docker-note.md    # explains Docker, the Dockerfile and Compose
  teaching-note.md  # the design rationale, mapped to the lessons
  requirements.txt  # Python packages
  docs/             # static preview published with GitHub Pages
```

## Deployment note (SECRET_KEY)

For local teaching the default `SECRET_KEY` in `.env` is fine. Before you put
this on a shared server, set a strong, unique `SECRET_KEY` in `.env` (for
example, a long random string) so session cookies cannot be forged.

## Troubleshooting

- **`Cannot connect to the Docker daemon`** — Docker Desktop is not running.
  Open it and wait for the whale icon to settle, then run
  `docker compose up --build -d` again.
- **`ModuleNotFoundError` / `flask: command not found`** — you are running the
  app on the host instead of in a container. Use `docker compose` (above); the
  host does not need Flask installed.
- **Database errors on start** — the app container starts only after the
  database containers report healthy, and it seeds the data itself. If a page
  shows a database error, run `docker compose logs app` to see the seed output.
- **Port already in use** — we use 5055; if something else holds it, stop that
  program or change the `5055:5055` mapping in `docker-compose.yml` to another
  host port.
