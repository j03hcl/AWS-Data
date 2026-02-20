#!/usr/bin/env python3
"""
Tablas:
  - customers.csv   : 5,000 clientes
  - products.csv    : 500 productos
  - orders.csv      : 20,000 órdenes
  - order_items.csv : 25,000 líneas de pedido

Total: ~50,500 filas / ~8MB

Uso:
  pip install faker
  python3 generate_data.py

Los archivos se guardan en ./seed/
"""

import csv
import os
import random
from datetime import datetime, timedelta

try:
    from faker import Faker
except ImportError:
    print("ERROR: Instalar faker con: pip install faker")
    raise

# ── Configuración ─────────────────────────────────────────────────────────────
SEED = 42
random.seed(SEED)

fake = Faker("en_US")
Faker.seed(SEED)

OUTPUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "seed")
os.makedirs(OUTPUT_DIR, exist_ok=True)

# Volumen de datos
NUM_CUSTOMERS   = 5_000
NUM_PRODUCTS    = 500
NUM_ORDERS      = 20_000
NUM_ORDER_ITEMS = 25_000

# Catálogos
CATEGORIES = [
    "Electronics", "Clothing", "Books", "Home & Garden",
    "Sports", "Beauty", "Toys", "Food & Beverage",
]

BRANDS = {
    "Electronics":    ["TechPro", "ElectraMax", "NovaTech", "CircuitBay", "DigitalEdge"],
    "Clothing":       ["StyleHub", "FashionForward", "UrbanThread", "ChicWear", "TrendSet"],
    "Books":          ["PageTurner", "InkPress", "StoryVault", "ReadMore", "WordCraft"],
    "Home & Garden":  ["HomeBase", "GardenGrow", "LivingSpace", "NestCo", "BloomHouse"],
    "Sports":         ["ActiveLife", "SportEdge", "FitGear", "ProMove", "AthletePro"],
    "Beauty":         ["GlowUp", "SkinLux", "PureBeauty", "RadiantCo", "LuminaSkin"],
    "Toys":           ["PlayWorld", "FunFactory", "ToyVault", "KidZone", "JoyLand"],
    "Food & Beverage":["TasteBuddy", "FreshFarm", "NutriFlow", "GourmetBox", "PureSip"],
}

COUNTRIES = ["US", "CA", "GB", "AU", "DE", "FR", "MX", "BR"]
COUNTRY_WEIGHTS = [0.35, 0.15, 0.15, 0.10, 0.08, 0.07, 0.05, 0.05]

GENDERS = ["M", "F", "O"]
GENDER_WEIGHTS = [0.45, 0.50, 0.05]

ORDER_STATUSES = ["PENDING", "PROCESSING", "SHIPPED", "DELIVERED", "CANCELLED", "REFUNDED"]
STATUS_WEIGHTS  = [0.03, 0.07, 0.15, 0.60, 0.10, 0.05]


# ── Helpers ───────────────────────────────────────────────────────────────────
def random_date(start: datetime, end: datetime) -> datetime:
    delta = end - start
    return start + timedelta(seconds=random.randint(0, int(delta.total_seconds())))


def write_csv(filename: str, rows: list[dict], fieldnames: list[str]) -> None:
    path = os.path.join(OUTPUT_DIR, filename)
    with open(path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)
    size_kb = os.path.getsize(path) / 1024
    print(f"  ✓ {filename:<25} {len(rows):>7,} filas  ({size_kb:>8.1f} KB)")


# ── 1. Customers ──────────────────────────────────────────────────────────────
print(f"\nGenerando {NUM_CUSTOMERS:,} customers...")
REGISTER_START = datetime(2021, 1, 1)
REGISTER_END   = datetime(2022, 12, 31)

customers = []
for i in range(1, NUM_CUSTOMERS + 1):
    country = random.choices(COUNTRIES, weights=COUNTRY_WEIGHTS)[0]
    gender  = random.choices(GENDERS,  weights=GENDER_WEIGHTS)[0]
    age     = random.randint(18, 75)

    customers.append({
        "customer_id": i,
        "first_name":  fake.first_name_male() if gender == "M" else fake.first_name_female(),
        "last_name":   fake.last_name(),
        "email":       fake.email(),
        "phone":       fake.phone_number()[:20],
        "country":     country,
        "city":        fake.city()[:60],
        "age":         age,
        "gender":      gender,
        "created_at":  random_date(REGISTER_START, REGISTER_END).strftime("%Y-%m-%d %H:%M:%S"),
    })

write_csv(
    "customers.csv",
    customers,
    ["customer_id", "first_name", "last_name", "email", "phone",
     "country", "city", "age", "gender", "created_at"],
)


# ── 2. Products ───────────────────────────────────────────────────────────────
print(f"\nGenerando {NUM_PRODUCTS:,} products...")
PRODUCT_START = datetime(2021, 1, 1)
PRODUCT_END   = datetime(2022, 6, 30)

# Distribución de categorías: algunas más frecuentes
CATEGORY_WEIGHTS = [0.20, 0.18, 0.12, 0.12, 0.10, 0.10, 0.10, 0.08]

products = []
product_prices = {}  # {product_id: price} para usar en order_items

for i in range(1, NUM_PRODUCTS + 1):
    category = random.choices(CATEGORIES, weights=CATEGORY_WEIGHTS)[0]
    brand    = random.choice(BRANDS[category])

    # Precios por categoría (distribución realista)
    if category == "Electronics":
        price = round(random.uniform(29.99, 999.99), 2)
    elif category in ("Books", "Food & Beverage"):
        price = round(random.uniform(4.99, 49.99), 2)
    elif category == "Clothing":
        price = round(random.uniform(9.99, 249.99), 2)
    else:
        price = round(random.uniform(9.99, 299.99), 2)

    cost = round(price * random.uniform(0.30, 0.65), 2)
    product_prices[i] = price

    adjective = random.choice([
        "Premium", "Ultra", "Pro", "Deluxe", "Elite",
        "Advanced", "Smart", "Essential", "Classic", "Modern",
    ])
    noun = fake.word().capitalize()

    products.append({
        "product_id":   i,
        "product_name": f"{adjective} {brand} {noun}"[:60],
        "category":     category,
        "brand":        brand,
        "sku":          fake.bothify(text="??-####-??").upper(),
        "price":        price,
        "cost":         cost,
        "stock_qty":    random.randint(0, 1000),
        "created_at":   random_date(PRODUCT_START, PRODUCT_END).strftime("%Y-%m-%d %H:%M:%S"),
    })

write_csv(
    "products.csv",
    products,
    ["product_id", "product_name", "category", "brand", "sku",
     "price", "cost", "stock_qty", "created_at"],
)


# ── 3. Orders ─────────────────────────────────────────────────────────────────
print(f"\nGenerando {NUM_ORDERS:,} orders...")
ORDER_START = datetime(2022, 1, 1)
ORDER_END   = datetime(2024, 12, 31)

customer_ids = [c["customer_id"] for c in customers]

orders          = []
order_totals    = {}  # {order_id: total} actualizado al generar order_items

for i in range(1, NUM_ORDERS + 1):
    order_date = random_date(ORDER_START, ORDER_END)
    status     = random.choices(ORDER_STATUSES, weights=STATUS_WEIGHTS)[0]
    customer_id = random.choice(customer_ids)

    orders.append({
        "order_id":     i,
        "customer_id":  customer_id,
        "order_date":   order_date.strftime("%Y-%m-%d"),
        "status":       status,
        "total_amount": 0.0,   # Se actualiza abajo
        "shipping_addr": fake.address().replace("\n", ", ")[:200],
        "created_at":   order_date.strftime("%Y-%m-%d %H:%M:%S"),
    })
    order_totals[i] = 0.0

write_csv(
    "orders.csv",
    orders,
    ["order_id", "customer_id", "order_date", "status",
     "total_amount", "shipping_addr", "created_at"],
)


# ── 4. Order Items ────────────────────────────────────────────────────────────
print(f"\nGenerando {NUM_ORDER_ITEMS:,} order_items...")
order_ids   = [o["order_id"] for o in orders]
product_ids = list(product_prices.keys())

# Distribución de productos: algunos se venden más (distribución Zipf-like)
product_weights = [1 / (idx + 1) ** 0.5 for idx in range(len(product_ids))]
total_weight = sum(product_weights)
product_weights = [w / total_weight for w in product_weights]

order_items = []
for i in range(1, NUM_ORDER_ITEMS + 1):
    order_id   = random.choice(order_ids)
    product_id = random.choices(product_ids, weights=product_weights)[0]
    quantity   = random.choices([1, 2, 3, 4, 5], weights=[0.50, 0.25, 0.13, 0.07, 0.05])[0]
    unit_price = product_prices[product_id]
    line_total = round(quantity * unit_price, 2)

    order_totals[order_id] += line_total

    order_items.append({
        "order_item_id": i,
        "order_id":      order_id,
        "product_id":    product_id,
        "quantity":      quantity,
        "unit_price":    unit_price,
        "line_total":    line_total,
    })

write_csv(
    "order_items.csv",
    order_items,
    ["order_item_id", "order_id", "product_id", "quantity", "unit_price", "line_total"],
)

# Actualizar totals en orders.csv
print("\nActualizando total_amount en orders.csv...")
for order in orders:
    order["total_amount"] = round(order_totals[order["order_id"]], 2)

write_csv(
    "orders.csv",
    orders,
    ["order_id", "customer_id", "order_date", "status",
     "total_amount", "shipping_addr", "created_at"],
)


# ── Resumen ───────────────────────────────────────────────────────────────────
total_rows = NUM_CUSTOMERS + NUM_PRODUCTS + NUM_ORDERS + NUM_ORDER_ITEMS
total_size = sum(
    os.path.getsize(os.path.join(OUTPUT_DIR, f))
    for f in os.listdir(OUTPUT_DIR)
    if f.endswith(".csv")
)

print(f"\n{'='*50}")
print(f"  Generación completada:")
print(f"    Customers   : {NUM_CUSTOMERS:>7,}")
print(f"    Products    : {NUM_PRODUCTS:>7,}")
print(f"    Orders      : {NUM_ORDERS:>7,}")
print(f"    Order Items : {NUM_ORDER_ITEMS:>7,}")
print(f"    Total filas : {total_rows:>7,}")
print(f"    Tamaño total: {total_size/1024/1024:.1f} MB")
print(f"    Directorio  : {OUTPUT_DIR}")
print(f"{'='*50}")
print("\nPróximo paso:")
print("  bash ../scripts/upload_seed_data.sh")
