FROM python:3.9-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install -r requirements.txt

COPY app/ ./app/
COPY wsgi_server.py .

# Utiliser gevent pour le support WebSocket
CMD ["python", "wsgi_server.py"]
