"""
One-shot helper: insert (or upsert) a single user into the RDS `users`
table so the Flutter app can log in.

Usage (after `alembic upgrade head` has created the tables):

    python seed_user.py

Edit the constants below if you want a different username/password.
The password is bcrypt-hashed before it touches the database.
"""

from __future__ import annotations

import asyncio

import asyncpg
from passlib.context import CryptContext


# Tweak these if you want a different login.
USER_ID = "cli_doctor_001"
USERNAME = "doctor"
PASSWORD = "CarePlan2026!"

# RDS connection — same values as .env, kept here so this script
# is self-contained and runnable without dotenv parsing.
DB_HOST = "careplan-db.cw3emk4aiecz.us-east-1.rds.amazonaws.com"
DB_PORT = 5432
DB_NAME = "postgres"
DB_USER = "postgres"
DB_PASSWORD = "6op]IU4~sURtU|6KyCuL-AIxf0gZ"


async def main() -> None:
    pw_hash = CryptContext(schemes=["bcrypt"], bcrypt__rounds=12).hash(PASSWORD)
    conn = await asyncpg.connect(
        host=DB_HOST,
        port=DB_PORT,
        user=DB_USER,
        password=DB_PASSWORD,
        database=DB_NAME,
        ssl="require",
    )
    try:
        await conn.execute(
            """
            INSERT INTO users (id, username, password_hash)
            VALUES ($1, $2, $3)
            ON CONFLICT (username) DO UPDATE
                SET password_hash = EXCLUDED.password_hash
            """,
            USER_ID,
            USERNAME,
            pw_hash,
        )
        print(f"OK — user '{USERNAME}' (id='{USER_ID}') is ready.")
        print(f"     Login with username '{USERNAME}' and password '{PASSWORD}'.")
    finally:
        await conn.close()


if __name__ == "__main__":
    asyncio.run(main())
