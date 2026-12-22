# EduDB Flask app image.
#
# Builds the web app (app.py + templates + seed data) into a runnable image.
# The databases (PostgreSQL, MongoDB) come from Docker Hub, not from here.
FROM python:3.12-slim

# Don't write .pyc files and keep stdout/logs unbuffered in the container.
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Install dependencies first so the layer is cached across code changes.
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

# Copy the application: the Flask app, the seed script, the schema and the
# templates. The Parquet file is intentionally left out (.dockerignore) and is
# regenerated inside the container when seed.py runs.
COPY app.py seed.py schema.sql ./
COPY templates/ ./templates/
COPY data/ ./data/

EXPOSE 5055

# Seed the databases (compose waits for PostgreSQL + MongoDB to be healthy),
# then start Flask bound to all interfaces so the host browser can reach it.
CMD ["sh", "-c", "python seed.py && flask run --host 0.0.0.0 --port 5055"]
