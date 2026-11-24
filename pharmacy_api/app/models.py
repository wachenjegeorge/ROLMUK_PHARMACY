from sqlalchemy import (
    Column, Integer, String, Numeric, Boolean, ForeignKey,
    DateTime, Text, Table, Date
)
from sqlalchemy.orm import relationship
from sqlalchemy.sql import func
from .database import Base

# Association table for many-to-many role_permissions
role_permissions = Table(
    "role_permissions",
    Base.metadata,
    Column("role_id", Integer, ForeignKey("roles.id"), primary_key=True),
    Column("permission_id", Integer, ForeignKey("permissions.id"), primary_key=True)
)

class Role(Base):
    __tablename__ = "roles"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(50), unique=True, nullable=False)
    users = relationship("User", back_populates="role")
    permissions = relationship("Permission", secondary=role_permissions, back_populates="roles")

class Permission(Base):
    __tablename__ = "permissions"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), unique=True, nullable=False)
    roles = relationship("Role", secondary=role_permissions, back_populates="permissions")

class User(Base):
    __tablename__ = "users"
    id = Column(Integer, primary_key=True, index=True)
    username = Column(String(50), unique=True, index=True, nullable=False)
    password_hash = Column(String(255), nullable=False)
    full_name = Column(String(100))
    phone = Column(String(20))
    role_id = Column(Integer, ForeignKey("roles.id"))
    is_active = Column(Boolean, default=True)
    role = relationship("Role", back_populates="users")

class DrugClass(Base):
    __tablename__ = "drug_classes"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(100), unique=True, nullable=False)
    molecules = relationship("DrugMolecule", back_populates="drug_class")

class DrugMolecule(Base):
    __tablename__ = "drug_molecules"
    id = Column(Integer, primary_key=True, index=True)
    class_id = Column(Integer, ForeignKey("drug_classes.id"))
    name = Column(String(200), nullable=False)
    drug_class = relationship("DrugClass", back_populates="molecules")
    products = relationship("Product", back_populates="molecule")

class Product(Base):
    __tablename__ = "products"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(255), nullable=False)
    product_code = Column(String(50), unique=True, index=True)
    barcode = Column(String(50), unique=True, nullable=True)
    category = Column(String(20), default="Drug")
    buying_price = Column(Numeric(10,2), default=0)
    price = Column(Numeric(10,2), default=0)
    quantity = Column(Integer, default=0)
    reorder_level = Column(Integer, default=5)
    supplier = Column(String(255))
    supplier_invoice = Column(String(255))
    vat_applicable = Column(Boolean, default=True)
    controlled = Column(Boolean, default=False)
    max_allowed = Column(Integer, default=0)
    molecule_id = Column(Integer, ForeignKey("drug_molecules.id"), nullable=True)
    last_updated = Column(DateTime, server_default=func.now(), onupdate=func.now())
    is_active = Column(Boolean, default=True)

    molecule = relationship("DrugMolecule", back_populates="products")
    batches = relationship("ProductBatch", back_populates="product")
    stock_history = relationship("StockHistory", back_populates="product")

class ProductBatch(Base):
    __tablename__ = "product_batches"
    id = Column(Integer, primary_key=True, index=True)
    product_id = Column(Integer, ForeignKey("products.id"))
    batch_number = Column(String(100))
    quantity = Column(Integer)
    expiry_date = Column(Date)
    buying_price = Column(Numeric(10,2))
    selling_price = Column(Numeric(10,2))
    created_at = Column(DateTime, server_default=func.now())
    product = relationship("Product", back_populates="batches")
    supplier = Column(String, nullable=True)

class StockHistory(Base):
    __tablename__ = "stock_history"
    id = Column(Integer, primary_key=True, index=True)
    product_id = Column(Integer, ForeignKey("products.id"))
    action = Column(String(20))
    quantity = Column(Integer)
    note = Column(Text)
    created_at = Column(DateTime, server_default=func.now())
    product = relationship("Product", back_populates="stock_history")

class Sale(Base):
    __tablename__ = "sales"
    id = Column(Integer, primary_key=True, index=True)
    invoice_no = Column(String(50), unique=True, index=True)
    total = Column(Numeric(10,2), nullable=False)
    vat = Column(Numeric(10,2), default=0)
    discount = Column(Numeric(10,2), default=0)
    payment_method = Column(String(50))
    cashier_id = Column(Integer, ForeignKey("users.id"))
    customer_name = Column(String(255), nullable=True)
    customer_phone = Column(String(20), nullable=True)
    date = Column(DateTime, server_default=func.now())
    items = relationship("SaleItem", back_populates="sale")
    cashier = relationship("User")

class SaleItem(Base):
    __tablename__ = "sale_items"
    id = Column(Integer, primary_key=True, index=True)
    sale_id = Column(Integer, ForeignKey("sales.id"))
    product_id = Column(Integer, ForeignKey("products.id"))
    quantity = Column(Integer)
    price = Column(Numeric(10,2))
    buying_price = Column(Numeric(10,2))
    vat = Column(Numeric(10,2))
    controlled = Column(Boolean)
    customer_name = Column(String(255), nullable=True)
    customer_code = Column(String(50), nullable=True)
    prescription_file = Column(String(255))
    batch_id = Column(Integer, ForeignKey("product_batches.id"))
    sale = relationship("Sale", back_populates="items")
    product = relationship("Product")
    batch = relationship("ProductBatch")

    @property
    def product_name(self):
        return self.product.name if self.product else None

    @property
    def batch_number(self):
        return self.batch.batch_number if self.batch else None

    @property
    def batch_expiry(self):
        return self.batch.expiry_date if self.batch else None

class Customer(Base):
    __tablename__ = "customers"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(255), nullable=False)
    phone = Column(String(20))
    age = Column(Integer)
    gender = Column(String(10))
    address = Column(Text)
    created_at = Column(DateTime, server_default=func.now())
    visits = relationship("CustomerVisit", back_populates="customer")

class CustomerVisit(Base):
    __tablename__ = "customer_visits"
    id = Column(Integer, primary_key=True, index=True)
    customer_id = Column(Integer, ForeignKey("customers.id"))
    user_id = Column(Integer, ForeignKey("users.id"))
    visit_date = Column(DateTime, server_default=func.now())
    notes = Column(Text)
    customer = relationship("Customer", back_populates="visits")
    user = relationship("User")

class ControlledDispense(Base):
    __tablename__ = "controlled_dispense"
    id = Column(Integer, primary_key=True, index=True)
    sale_id = Column(Integer, ForeignKey("sales.id"))
    product_id = Column(Integer, ForeignKey("products.id"))
    customer_name = Column(String(255))
    customer_code = Column(String(50))
    max_allowed = Column(Integer)
    dispensed = Column(Integer)
    file_path = Column(String(255))
    date = Column(DateTime, server_default=func.now())
    product = relationship("Product")

class MpesaTransaction(Base):
    __tablename__ = "mpesa_transactions"
    id = Column(Integer, primary_key=True, index=True)
    sale_id = Column(Integer, ForeignKey("sales.id"), nullable=True)
    merchant_request_id = Column(String(100))
    checkout_request_id = Column(String(100))
    result_code = Column(Integer)
    result_desc = Column(Text)
    amount = Column(Numeric(10,2))
    mpesa_receipt_number = Column(String(50))
    transaction_date = Column(DateTime)
    phone_number = Column(String(20))

class AgentTransaction(Base):
    __tablename__ = "agent_transactions"
    id = Column(Integer, primary_key=True, index=True)
    provider = Column(String(20))
    transaction_type = Column(String(20))
    amount = Column(Numeric(10,2))
    customer_phone = Column(String(20))
    reference = Column(String(100))
    status = Column(String(20), default="COMPLETED")
    user_id = Column(Integer, ForeignKey("users.id"))
    created_at = Column(DateTime, server_default=func.now())
    user = relationship("User")

class Cart(Base):
    __tablename__ = "carts"
    id = Column(Integer, primary_key=True, index=True)
    created_by = Column(Integer, ForeignKey("users.id"))
    status = Column(String(20), default="PENDING")
    created_at = Column(DateTime, server_default=func.now())
    items = relationship("CartItem", back_populates="cart")
    creator = relationship("User")

class CartItem(Base):
    __tablename__ = "cart_items"
    id = Column(Integer, primary_key=True, index=True)
    cart_id = Column(Integer, ForeignKey("carts.id"))
    product_id = Column(Integer, ForeignKey("products.id"))
    quantity = Column(Integer)
    product = relationship("Product")
    cart = relationship("Cart", back_populates="items")

class Supplier(Base):
    __tablename__ = "suppliers"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String(255), nullable=False)
    phone = Column(String(20))
    email = Column(String(255))
    address = Column(Text)
    created_at = Column(DateTime, server_default=func.now())
    purchase_orders = relationship("PurchaseOrder", back_populates="supplier")

class PurchaseOrder(Base):
    __tablename__ = "purchase_orders"
    id = Column(Integer, primary_key=True, index=True)
    supplier_id = Column(Integer, ForeignKey("suppliers.id"))
    user_id = Column(Integer, ForeignKey("users.id"))
    order_date = Column(DateTime, server_default=func.now())
    status = Column(String(20), default="PENDING")
    total_amount = Column(Numeric(10,2), default=0)
    note = Column(Text)
    created_at = Column(DateTime, server_default=func.now())
    supplier = relationship("Supplier", back_populates="purchase_orders")
    items = relationship("PurchaseOrderItem", back_populates="purchase_order")
    user = relationship("User")

class ReturnRefund(Base):
    __tablename__ = "return_refunds"
    id = Column(Integer, primary_key=True, index=True)
    original_sale_id = Column(Integer, ForeignKey("sales.id"))
    user_id = Column(Integer, ForeignKey("users.id"))
    return_date = Column(DateTime, server_default=func.now())
    total_refund = Column(Numeric(10,2), default=0)
    reason = Column(Text, nullable=True)
    status = Column(String(20), default="COMPLETED")
    items = relationship("ReturnRefundItem", back_populates="return_refund")
    user = relationship("User")
    original_sale = relationship("Sale")

class ReturnRefundItem(Base):
    __tablename__ = "return_refund_items"
    id = Column(Integer, primary_key=True, index=True)
    return_refund_id = Column(Integer, ForeignKey("return_refunds.id"))
    sale_item_id = Column(Integer, ForeignKey("sale_items.id"))
    product_id = Column(Integer, ForeignKey("products.id"))
    quantity = Column(Integer)
    refund_amount = Column(Numeric(10,2))
    return_refund = relationship("ReturnRefund", back_populates="items")
    product = relationship("Product")
    sale_item = relationship("SaleItem")

class PurchaseOrderItem(Base):
    __tablename__ = "purchase_order_items"
    id = Column(Integer, primary_key=True, index=True)
    purchase_order_id = Column(Integer, ForeignKey("purchase_orders.id"))
    product_id = Column(Integer, ForeignKey("products.id"))
    quantity = Column(Integer)
    buying_price = Column(Numeric(10,2))
    selling_price = Column(Numeric(10,2), nullable=True)
    received_quantity = Column(Integer, default=0)
    batch_number = Column(String(100), nullable=True)
    expiry_date = Column(Date, nullable=True)
    purchase_order = relationship("PurchaseOrder", back_populates="items")
    product = relationship("Product")

class Prescription(Base):
    __tablename__ = "prescriptions"
    id = Column(Integer, primary_key=True, index=True)
    sale_item_id = Column(Integer, ForeignKey("sale_items.id"))
    file_path = Column(String(255))
    uploaded_by = Column(Integer, ForeignKey("users.id"))
    uploaded_at = Column(DateTime, server_default=func.now())
    sale_item = relationship("SaleItem")
    uploader = relationship("User")


# ============================================================
# Shift / Z-Report
# ============================================================
class ShiftReport(Base):
    __tablename__ = "shift_reports"
    id = Column(Integer, primary_key=True, index=True)
    cashier_id = Column(Integer, ForeignKey("users.id"))
    opened_at = Column(DateTime, server_default=func.now())
    closed_at = Column(DateTime, nullable=True)
    opening_float = Column(Numeric(10,2), default=0)

    total_sales = Column(Numeric(10,2), default=0)
    total_cash_sales = Column(Numeric(10,2), default=0)
    total_mpesa_sales = Column(Numeric(10,2), default=0)
    total_card_sales = Column(Numeric(10,2), default=0)
    total_other_sales = Column(Numeric(10,2), default=0)
    total_vat = Column(Numeric(10,2), default=0)
    total_discount = Column(Numeric(10,2), default=0)
    transaction_count = Column(Integer, default=0)
    refunds_total = Column(Numeric(10,2), default=0)

    # NEW: expenses
    total_expenses = Column(Numeric(10,2), default=0)
    cash_expenses = Column(Numeric(10,2), default=0)

    expected_cash = Column(Numeric(10,2), nullable=True)
    closing_cash_counted = Column(Numeric(10,2), nullable=True)
    over_short = Column(Numeric(10,2), nullable=True)

    notes = Column(Text, nullable=True)
    status = Column(String(20), default="OPEN")  # OPEN, CLOSED

    cashier = relationship("User")
    expenses = relationship("Expense", back_populates="shift")


# ============================================================
# Expense / Petty Cash
# ============================================================
class Expense(Base):
    __tablename__ = "expenses"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"))
    shift_id = Column(Integer, ForeignKey("shift_reports.id"), nullable=True)
    category = Column(String(50), nullable=False)   # Transport, Utilities, etc.
    description = Column(Text, nullable=True)
    amount = Column(Numeric(10,2), nullable=False)
    payment_method = Column(String(20), default="Cash")  # Cash | M-Pesa | Card | Other
    reference = Column(String(100), nullable=True)  # e.g. receipt no.
    expense_date = Column(DateTime, server_default=func.now())
    created_at = Column(DateTime, server_default=func.now())

    user = relationship("User")
    shift = relationship("ShiftReport", back_populates="expenses")


# ============================================================
# Stock Take / Physical Count
# ============================================================
class StockTake(Base):
    __tablename__ = "stock_takes"
    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("users.id"))
    started_at = Column(DateTime, server_default=func.now())
    completed_at = Column(DateTime, nullable=True)
    applied_at = Column(DateTime, nullable=True)
    status = Column(String(20), default="DRAFT")
    category_filter = Column(String(20), nullable=True)
    supplier_filter = Column(String(255), nullable=True)
    notes = Column(Text, nullable=True)

    total_items = Column(Integer, default=0)
    total_expected_units = Column(Integer, default=0)
    total_counted_units = Column(Integer, default=0)
    total_variance_units = Column(Integer, default=0)
    total_variance_value = Column(Numeric(10,2), default=0)

    user = relationship("User")
    items = relationship("StockTakeItem", back_populates="stock_take",
                         cascade="all, delete-orphan")


class StockTakeItem(Base):
    __tablename__ = "stock_take_items"
    id = Column(Integer, primary_key=True, index=True)
    stock_take_id = Column(Integer, ForeignKey("stock_takes.id"))
    product_id = Column(Integer, ForeignKey("products.id"))
    batch_id = Column(Integer, ForeignKey("product_batches.id"))

    product_name = Column(String(255))
    product_code = Column(String(50))
    batch_number = Column(String(100))
    expiry_date = Column(Date, nullable=True)
    buying_price = Column(Numeric(10,2), default=0)

    expected_qty = Column(Integer, default=0)
    counted_qty = Column(Integer, nullable=True)
    variance = Column(Integer, nullable=True)
    variance_value = Column(Numeric(10,2), nullable=True)
    notes = Column(Text, nullable=True)

    stock_take = relationship("StockTake", back_populates="items")
    product = relationship("Product")
    batch = relationship("ProductBatch")