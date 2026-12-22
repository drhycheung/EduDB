# EduDB — Docker note: what Docker, a Dockerfile and Docker Compose are

This note explains the container setup behind the EduDB application. It is
written for the teacher and for students who want to understand the *how* of
running the application, not just the commands. The course is **INT4087 — Web
Database Applications for Data Analytics** (EdUHK). To run the application, see
[README.md](README.md); for the *why* behind the design, see
[teaching-note.md](teaching-note.md).

---

## 1. One idea: the container

A **container** is a small, isolated box that holds an application and its
dependencies. It is "isolated" in three ways:

- its own file system, so files inside do not spill out onto your computer;
- its own processes, so it starts and stops independently;
- its own network, so it can talk to other containers by name.

Because the box is self-contained, an application runs **the same way on every
computer** — macOS, Windows or Linux. This removes the "works on my machine"
problem that appears when every student installs different programs by hand.

A container is **not** a virtual machine. A virtual machine copies a whole
operating system; a container shares the host operating system's kernel and adds
only the small amount that the application needs. Containers are therefore much
lighter and start in a second or two. Docker is the most common tool for making
and running containers, and it is the one EduDB uses.

Two words are easy to confuse, so keep them distinct:

| Word | Meaning | Analogy |
|------|---------|---------|
| **Image** | A read-only recipe / snapshot from which a container is created | The mould |
| **Container** | A running instance of an image | The object made from the mould |

You download or build an *image*, then you *run* a container from it. One image
can run many containers at once.

---

## 2. Where images come from: pull vs build

An image reaches your computer in one of two ways.

1. **Pull.** Someone already built the image and published it to a registry (the
   public one is **Docker Hub**). You download it with `docker pull`. EduDB pulls
   two official images this way:
   - `postgres:16` — the PostgreSQL database server;
   - `mongo:7` — the MongoDB database server.

   These images are maintained by the PostgreSQL and MongoDB projects, so we
   trust them as-is and never build them ourselves.

2. **Build.** The image does not exist yet, so you create it from a set of
   instructions. Those instructions live in a file called a **Dockerfile**. EduDB
   builds one image this way:
   - the **Flask application** — your own code, so no ready-made image exists.

The EduDB command `docker compose up --build -d` does both: it *pulls* the two
official database images and *builds* the Flask app image, all in one step.

---

## 3. The Dockerfile: how the app image is built

A **Dockerfile** is a plain text file of build steps. Each step adds one layer to
the image. When you run `docker build` (or `docker compose up --build`), Docker
runs the steps in order and produces an image.

Here is the EduDB `Dockerfile`, with the job of each step in plain words:

```dockerfile
FROM python:3.12-slim
```

Start from an official base image that already contains Python. This is why
students do **not** need Python installed on their own computer: Python arrives
inside the image. "slim" means the smaller, minimal version of that base image,
which keeps the download small.

```dockerfile
ENV PYTHONDONTWRITEBYTECODE=1     PYTHONUNBUFFERED=1
```

Two housekeeping settings for Python inside the container.

```dockerfile
WORKDIR /app
```

Set the working folder; every later step happens inside `/app`.

```dockerfile
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt
```

Copy the list of Python packages and install them. Because this step changes
rarely, Docker caches it, so a rebuild after changing only the app code is fast.

```dockerfile
COPY app.py seed.py schema.sql ./
COPY templates/ ./templates/
COPY data/ ./data/
```

Copy the application: the Flask file, the seed script, the SQL schema, the HTML
templates and the CSV/JSON data.

```dockerfile
EXPOSE 5055
```

Declare the port the app listens on. (The `-p 5055:5055` mapping in Compose is
what actually connects it to your browser.)

```dockerfile
CMD ["sh", "-c", "python seed.py && flask run --host 0.0.0.0 --port 5055"]
```

The command the container runs when it starts: first `seed.py` loads the sample
data into the databases, then Flask starts serving pages on port 5055.

The key takeaway: a Dockerfile is a **repeatable recipe**. Any student who runs
it builds the exact same app image, on any machine.

---

## 4. Docker Compose: how several containers work together

The EduDB application needs **three** containers — the Flask app, PostgreSQL and
MongoDB — that must start together and talk to each other. Docker Compose
describes that group in one file, `docker-compose.yml`, and manages them as a
unit. One command (`docker compose up`) starts the whole group.

The EduDB file has three services (a "service" is Compose's word for a container
defined in the file):

```yaml
services:
  postgresql:        # the relational database
    image: postgres:16
    ...

  mongo:             # the document database
    image: mongo:7
    ...

  app:               # the Flask application
    build: .         # build from the Dockerfile, not a published image
    environment:
      PG_HOST: postgresql
      MONGO_HOST: mongo
    ...
```

A few details matter for teaching:

- **`image:` vs `build:`.** The two databases use `image:`, meaning "pull this
  published image". The app uses `build: .`, meaning "build an image from the
  Dockerfile in the current folder". This is exactly the pull-versus-build split
  from section 2.

- **Service names are hostnames.** Inside the Compose network, each service is
  reachable by its name: the app connects to PostgreSQL by writing `PG_HOST:
  postgresql`, not by an IP address. Compose wires the networking so the names
  resolve.

- **`depends_on` with a health check.** The app must not start before the
  databases are ready. Compose waits for the PostgreSQL and MongoDB health
  checks to pass before it starts the app. This is why the app's seed step
  always finds both databases waiting for it.

- **`volumes`.** Named volumes (`edudb-data`, `edudb-mongo`) keep the database
  data on your computer even after the containers stop, so the data survives a
  `docker compose down`. `down -v` deletes them for a clean reset.

---

## 5. How the three fit together

The picture for starting EduDB:

```
docker compose up --build -d
        │
        ├── pull  postgres:16        → run container "postgresql"
        ├── pull  mongo:7            → run container "mongo"
        └── build (Dockerfile)        → run container "app"
                                            │
                                            ├── seed.py  loads data
                                            └── flask run on :5055
```

One file (`docker-compose.yml`) describes the group, one file (`Dockerfile`)
describes how to build the app, and one command starts everything. The student
needs only Docker Desktop — no Python, no PostgreSQL installer, no MongoDB
installer.

---

## 6. Changing the database password

The running app connects to PostgreSQL with the default user `postgres` and the
default password `postgres`. To set a different password, change it in two
places in `docker-compose.yml`:

```yaml
postgresql:
  environment:
    POSTGRES_PASSWORD: postgres   # ← the password PostgreSQL is created with
    ...
app:
  environment:
    PG_PASSWORD: postgres          # ← the password the app uses to connect
```

Both lines must be set to the **same** new value, or the app will fail to
connect to the database.

The trap that catches most people: `POSTGRES_PASSWORD` is read only the **first
time the database volume is created**. Because the compose file stores the data
in a named volume, PostgreSQL keeps using the old password even after you edit
the file — the change simply never takes effect. As a result the app and the
database disagree, and the "changed" password still refuses to work.

The reliable way to change it is to **wipe the volume and start fresh**:

```bash
docker compose down -v        # delete the data volume (clean reset)
# edit the two passwords in docker-compose.yml ...
docker compose up --build -d  # re-initialise with the new password
```

The `-v` flag is what removes the old volume so PostgreSQL reads the new
`POSTGRES_PASSWORD` on its next first start.

If you want to keep the data and change only the password, run this inside the
running PostgreSQL container instead:

```bash
docker compose exec postgresql psql -U postgres -c "ALTER USER postgres PASSWORD 'new-password';"
```

then make `PG_PASSWORD` match. In either case, keep `POSTGRES_PASSWORD` and
`PG_PASSWORD` equal.

Note: MongoDB is configured **without** a password (`no authentication`), so
there is nothing to change for it. And DuckDB is an in-process engine with no
server, so it has no password either.

---

## 7. Useful commands (quick reference)

| Command | What it does |
|---------|--------------|
| `docker compose up --build -d` | Build the app image, then start all three containers in the background |
| `docker compose up -d` | Start the containers using images you already have |
| `docker compose down` | Stop the containers, keep data and images |
| `docker compose down -v` | Stop and delete the data (clean reset) |
| `docker compose down -v --rmi all` | Stop, delete data, and delete the images |
| `docker compose pull` | Re-download the two database images only |
| `docker images` | List the images on your computer |
| `docker ps` | List the running containers |
| `docker compose logs app` | Show the Flask app's output |
