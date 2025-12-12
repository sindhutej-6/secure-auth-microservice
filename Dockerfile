# Stage 1: Builder
FROM python:3.11-slim AS builder

WORKDIR /app

# Install build dependencies (Python packages installed to /root/.local)
COPY requirements.txt .
RUN pip install --user --no-cache-dir -r requirements.txt

# Stage 2: Runtime
FROM python:3.11-slim AS runtime

# Avoid interactive tzdata prompts
ENV DEBIAN_FRONTEND=noninteractive
# Critical: Set Timezone to UTC
ENV TZ=UTC

WORKDIR /app

# Install system tools (cron and tzdata) then clean apt lists
RUN apt-get update && apt-get install -y --no-install-recommends \
    cron \
    tzdata \
    && rm -rf /var/lib/apt/lists/*

# Configure timezone (safe non-interactive)
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

# Copy Python dependencies from builder
COPY --from=builder /root/.local /root/.local
ENV PATH=/root/.local/bin:$PATH

# Copy Application Code
COPY . .

# Create Volume Mount Points (for persistence)
RUN mkdir -p /data /cron && chmod 755 /data /cron

# Setup Cron Job
# Copy cron file into /etc/cron.d, ensure newline at EOF and correct permissions.
# NOTE: do NOT run crontab /etc/cron.d/2fa-cron — cron reads /etc/cron.d automatically.
COPY cron/2fa-cron /etc/cron.d/2fa-cron
RUN sed -i -e '$a\' /etc/cron.d/2fa-cron \
 && chmod 0644 /etc/cron.d/2fa-cron \
 && ls -l /etc/cron.d/2fa-cron \
 && echo "---- /etc/cron.d/2fa-cron (debug) ----" \
 && tail -n +1 /etc/cron.d/2fa-cron

# Expose API Port
EXPOSE 8080

# Start Command: runs cron (foreground) in background and then uvicorn as main process.
# cron -f runs in foreground; we background it so that uvicorn is PID 1 (keeps container alive).
CMD ["sh", "-c", "cron -f & uvicorn app.main:app --host 0.0.0.0 --port 8080"]