import clickhouse_connect
from dotenv import load_dotenv
import os

load_dotenv()

host = os.getenv("HOST")
user = os.getenv("USER_NAME")
password = os.getenv("PASSWORD")

client = clickhouse_connect.get_client(
    host=host,
    user=user,
    password=password,
    secure=True
)

print("Result: ", client.query("SELECT 1").result_set[0][0])