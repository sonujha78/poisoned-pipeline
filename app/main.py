import os
from contextlib import asynccontextmanager

import psycopg
from fastapi import FastAPI
from pydantic import BaseModel, Field

DB_URL = os.environ["DATABASE_URL"]


def db():
    return psycopg.connect(DB_URL, connect_timeout=3)


@asynccontextmanager
async def lifespan(_: FastAPI):
    with db() as conn:
        conn.execute(
            "CREATE TABLE IF NOT EXISTS orders ("
            "id SERIAL PRIMARY KEY, item TEXT NOT NULL, qty INT NOT NULL)"
        )
    yield


app = FastAPI(title="orders-api", lifespan=lifespan)


class Order(BaseModel):
    item: str = Field(min_length=1, max_length=100)
    qty: int = Field(gt=0, le=1000)


@app.get("/health")
def health():
    with db() as conn:
        conn.execute("SELECT 1")
    return {"status": "ok"}


@app.post("/orders", status_code=201)
def create_order(order: Order):
    with db() as conn:
        row = conn.execute(
            "INSERT INTO orders (item, qty) VALUES (%s, %s) RETURNING id",
            (order.item, order.qty),
        ).fetchone()
    return {"id": row[0], **order.model_dump()}


@app.get("/orders")
def list_orders():
    with db() as conn:
        rows = conn.execute(
            "SELECT id, item, qty FROM orders ORDER BY id DESC LIMIT 50"
        ).fetchall()
    return [{"id": r[0], "item": r[1], "qty": r[2]} for r in rows]
