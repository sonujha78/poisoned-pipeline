# DRILL ONLY: adds an old, vulnerable library on top of the app image
FROM poisoned-pipeline/orders-api:dev
USER root
RUN pip install --no-cache-dir urllib3==1.26.4
USER 10001
