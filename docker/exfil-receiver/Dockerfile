# Receptor de exfiltracion minimo. Solo stdlib de Python; sin dependencias.
FROM python:3.13-alpine

RUN adduser -D -u 10001 receiver && mkdir /data && chown receiver /data
COPY --chown=receiver receiver.py /app/receiver.py
USER receiver
EXPOSE 9000
CMD ["python", "-u", "/app/receiver.py"]
