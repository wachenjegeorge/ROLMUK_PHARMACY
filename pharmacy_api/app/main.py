from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .database import Base, engine
from .routers import (
    auth,
    users,
    products,
    sales,
    carts,
    agent_transactions,
    customers,
    suppliers,
    purchase_orders,
    returns,
    reports,
    drugs,
    prescriptions,
    shifts,
    stock_takes,
    expenses,
    ai,              # <-- NEW
)

Base.metadata.create_all(bind=engine)

app = FastAPI(
    title="Rolmuk Pharmacy POS API",
    version="1.0.0",
    description="Backend for Rolmuk Pharmacy POS",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router,               prefix="/auth",               tags=["auth"])
app.include_router(users.router,              prefix="/users",              tags=["users"])
app.include_router(products.router,           prefix="/products",           tags=["products"])
app.include_router(sales.router,              prefix="/sales",              tags=["sales"])
app.include_router(carts.router,              prefix="/carts",              tags=["carts"])
app.include_router(agent_transactions.router, prefix="/agent/transactions", tags=["agent"])
app.include_router(customers.router,          prefix="/customers",          tags=["customers"])
app.include_router(suppliers.router,          prefix="/suppliers",          tags=["suppliers"])
app.include_router(purchase_orders.router,    prefix="/purchase-orders",    tags=["purchase-orders"])
app.include_router(returns.router,            prefix="/returns",            tags=["returns"])
app.include_router(reports.router,            prefix="/reports",            tags=["reports"])
app.include_router(drugs.router,              prefix="/drugs",              tags=["drugs"])
app.include_router(prescriptions.router,      prefix="/prescriptions",      tags=["prescriptions"])
app.include_router(shifts.router,             prefix="/shifts",             tags=["shifts"])
app.include_router(stock_takes.router,        prefix="/stock-takes",        tags=["stock-takes"])
app.include_router(expenses.router,           prefix="/expenses",           tags=["expenses"])
app.include_router(ai.router,                prefix="/ai",                 tags=["ai"])

@app.get("/", tags=["root"])
def root():
    return {"status": "ok", "service": "Rolmuk Pharmacy POS API"}