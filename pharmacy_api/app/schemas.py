from pydantic import BaseModel, ConfigDict
from typing import Optional, List
from datetime import datetime, date

# ---------- User ----------
class UserBase(BaseModel):
    username: str
    full_name: Optional[str] = None
    phone: Optional[str] = None
    role: str

class UserCreate(UserBase):
    password: str

class UserLogin(BaseModel):
    username: str
    password: str

class UserOut(UserBase):
    id: int
    is_active: bool
    model_config = ConfigDict(from_attributes=True)

class UserUpdate(BaseModel):
    full_name: Optional[str] = None
    phone: Optional[str] = None

class PasswordChange(BaseModel):
    old_password: str
    new_password: str

class Token(BaseModel):
    access_token: str
    token_type: str = "bearer"

# ---------- Product ----------
class ProductBase(BaseModel):
    name: str
    category: str = "Drug"
    buying_price: float
    price: float
    quantity: int
    reorder_level: int = 5
    barcode: Optional[str] = None
    supplier: Optional[str] = None
    supplier_invoice: Optional[str] = None
    vat_applicable: bool = True
    controlled: bool = False
    max_allowed: int = 0
    molecule_id: Optional[int] = None

class ProductCreate(ProductBase):
    product_code: Optional[str] = None

class ProductUpdate(BaseModel):
    name: Optional[str] = None
    category: Optional[str] = None
    buying_price: Optional[float] = None
    price: Optional[float] = None
    quantity: Optional[int] = None
    reorder_level: Optional[int] = None
    barcode: Optional[str] = None
    supplier: Optional[str] = None
    supplier_invoice: Optional[str] = None
    vat_applicable: Optional[bool] = None
    controlled: Optional[bool] = None
    max_allowed: Optional[int] = None
    molecule_id: Optional[int] = None
    is_active: Optional[bool] = None

class ProductOut(ProductBase):
    id: int
    product_code: str
    last_updated: datetime
    is_active: bool
    model_config = ConfigDict(from_attributes=True)

# ---------- Bulk Import ----------
class BulkImportItem(BaseModel):
    product_name: str
    category: str = "Drug"
    supplier: Optional[str] = None
    supplier_invoice: Optional[str] = None
    batch_number: Optional[str] = None
    quantity: int
    buying_price: float
    selling_price: float
    expiry_date: date
    barcode: Optional[str] = None
    reorder_level: Optional[int] = 5
    vat_applicable: Optional[bool] = True
    controlled: Optional[bool] = False
    max_allowed: Optional[int] = 0
    molecule_id: Optional[int] = None

class BulkImportResult(BaseModel):
    total_processed: int
    products_created: int
    batches_created: int
    batches_updated: int
    errors: List[str] = []

# ---------- Sale ----------
class SaleItemCreate(BaseModel):
    product_id: int
    quantity: int
    customer_name: Optional[str] = None
    customer_code: Optional[str] = None
    prescription_file: Optional[str] = None

class SaleItemOut(BaseModel):
    id: int
    product_id: int
    product_name: Optional[str] = None
    quantity: int
    price: float
    buying_price: float
    vat: float
    controlled: bool
    customer_name: Optional[str]
    customer_code: Optional[str]
    prescription_file: Optional[str]
    batch_id: Optional[int] = None
    batch_number: Optional[str] = None
    batch_expiry: Optional[date] = None
    model_config = ConfigDict(from_attributes=True)

class SaleCreate(BaseModel):
    items: List[SaleItemCreate]
    payment_method: str = "Cash"
    discount: float = 0.0
    customer_name: Optional[str] = None
    customer_phone: Optional[str] = None

class SaleOut(BaseModel):
    id: int
    invoice_no: str
    total: float
    vat: float
    discount: float
    payment_method: str
    customer_name: Optional[str]
    customer_phone: Optional[str]
    date: datetime
    items: List[SaleItemOut] = []
    model_config = ConfigDict(from_attributes=True)

# ---------- Customer / Visit ----------
class CustomerBase(BaseModel):
    name: str
    phone: Optional[str] = None
    age: Optional[int] = None
    gender: Optional[str] = None
    address: Optional[str] = None

class CustomerCreate(CustomerBase):
    pass

class CustomerOut(CustomerBase):
    id: int
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)

class CustomerVisitCreate(BaseModel):
    customer_id: Optional[int] = None
    notes: Optional[str] = None

class CustomerVisitOut(BaseModel):
    id: int
    visit_date: datetime
    customer_id: Optional[int]
    user_id: Optional[int]
    notes: Optional[str]
    model_config = ConfigDict(from_attributes=True)

# ---------- Agent ----------
class AgentTransactionCreate(BaseModel):
    provider: str
    transaction_type: str
    amount: float
    customer_phone: Optional[str] = None
    reference: Optional[str] = None

class AgentTransactionOut(BaseModel):
    id: int
    provider: str
    transaction_type: str
    amount: float
    customer_phone: Optional[str]
    reference: Optional[str]
    status: str
    user_id: int
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)

# ---------- Cart ----------
class CartItemCreate(BaseModel):
    product_id: int
    quantity: int

class CartItemOut(BaseModel):
    id: int
    product_id: int
    quantity: int
    model_config = ConfigDict(from_attributes=True)

class CartCreate(BaseModel):
    items: List[CartItemCreate]

class CartOut(BaseModel):
    id: int
    created_by: int
    status: str
    created_at: datetime
    items: List[CartItemOut] = []
    model_config = ConfigDict(from_attributes=True)

# ---------- Product Batch ----------
class ProductBatchCreate(BaseModel):
    batch_number: str
    quantity: int
    expiry_date: date
    buying_price: Optional[float] = None
    selling_price: Optional[float] = None
    supplier: Optional[str] = None

class ProductBatchOut(BaseModel):
    id: int
    product_id: int
    batch_number: str
    quantity: int
    expiry_date: date
    buying_price: Optional[float]
    selling_price: Optional[float]
    supplier: Optional[str]
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)

# ---------- Drug Class & Molecule ----------
class DrugClassCreate(BaseModel):
    name: str

class DrugClassOut(BaseModel):
    id: int
    name: str
    model_config = ConfigDict(from_attributes=True)

class DrugMoleculeCreate(BaseModel):
    class_id: int
    name: str

class DrugMoleculeOut(BaseModel):
    id: int
    class_id: int
    name: str
    model_config = ConfigDict(from_attributes=True)

# ---------- Supplier ----------
class SupplierCreate(BaseModel):
    name: str
    phone: Optional[str] = None
    email: Optional[str] = None
    address: Optional[str] = None

class SupplierOut(BaseModel):
    id: int
    name: str
    phone: Optional[str]
    email: Optional[str]
    address: Optional[str]
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)

# ---------- Purchase Order ----------
class PurchaseOrderItemCreate(BaseModel):
    product_id: int
    quantity: int
    buying_price: float
    selling_price: Optional[float] = None
    batch_number: Optional[str] = None
    expiry_date: Optional[date] = None

class PurchaseOrderCreate(BaseModel):
    supplier_id: int
    note: Optional[str] = None
    items: List[PurchaseOrderItemCreate]

class PurchaseOrderItemOut(BaseModel):
    id: int
    product_id: int
    quantity: int
    buying_price: float
    selling_price: Optional[float]
    received_quantity: int
    batch_number: Optional[str]
    expiry_date: Optional[date]
    model_config = ConfigDict(from_attributes=True)

class PurchaseOrderOut(BaseModel):
    id: int
    supplier_id: int
    user_id: int
    order_date: datetime
    status: str
    total_amount: float
    note: Optional[str]
    items: List[PurchaseOrderItemOut] = []
    model_config = ConfigDict(from_attributes=True)

class PurchaseOrderReceive(BaseModel):
    items: List[dict]

# ---------- Return/Refund ----------
class ReturnRefundItemCreate(BaseModel):
    sale_item_id: int
    quantity: int

class ReturnRefundCreate(BaseModel):
    original_sale_id: int
    items: List[ReturnRefundItemCreate]
    reason: Optional[str] = None

class ReturnRefundItemOut(BaseModel):
    id: int
    product_id: int
    quantity: int
    refund_amount: float
    model_config = ConfigDict(from_attributes=True)

class ReturnRefundOut(BaseModel):
    id: int
    original_sale_id: int
    user_id: int
    return_date: datetime
    total_refund: float
    reason: Optional[str]
    status: str
    items: List[ReturnRefundItemOut] = []
    model_config = ConfigDict(from_attributes=True)

# ============================================================
# EXPENSES
# ============================================================
class ExpenseCreate(BaseModel):
    category: str
    description: Optional[str] = None
    amount: float
    payment_method: str = "Cash"     # Cash | M-Pesa | Card | Other
    reference: Optional[str] = None
    shift_id: Optional[int] = None   # optional link to a shift

class ExpenseOut(BaseModel):
    id: int
    user_id: int
    user_name: Optional[str] = None
    shift_id: Optional[int]
    category: str
    description: Optional[str]
    amount: float
    payment_method: str
    reference: Optional[str]
    expense_date: datetime
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)

# ============================================================
# SHIFT / Z-REPORT
# ============================================================
class ShiftOpenRequest(BaseModel):
    opening_float: float = 0.0
    notes: Optional[str] = None

class ShiftCloseRequest(BaseModel):
    closing_cash_counted: float
    notes: Optional[str] = None

class ShiftReportOut(BaseModel):
    id: int
    cashier_id: int
    cashier_name: Optional[str] = None
    role: Optional[str] = None
    opened_at: datetime
    closed_at: Optional[datetime]
    opening_float: float
    total_sales: float
    total_cash_sales: float
    total_mpesa_sales: float
    total_card_sales: float
    total_other_sales: float
    total_vat: float
    total_discount: float
    transaction_count: int
    refunds_total: float
    total_expenses: float
    cash_expenses: float
    expected_cash: Optional[float]
    closing_cash_counted: Optional[float]
    over_short: Optional[float]
    notes: Optional[str]
    status: str
    model_config = ConfigDict(from_attributes=True)


# ============================================================
# SUPERVISOR OVERVIEW
# ============================================================
class RoleShiftSummary(BaseModel):
    role: str
    shift_count: int
    total_sales: float
    total_expenses: float
    total_expected_cash: float
    total_over_short: float

class OpenShiftSummary(BaseModel):
    id: int
    cashier_name: Optional[str]
    role: Optional[str]
    opened_at: datetime
    total_sales: float
    total_expenses: float
    expected_cash: float

class SupervisorOverview(BaseModel):
    date: str
    total_shifts_today: int
    total_sales_today: float
    total_expenses_today: float
    by_role: List[RoleShiftSummary]
    open_shifts: List[OpenShiftSummary]
    recent_closed: List[ShiftReportOut]

# ============================================================
# STOCK TAKE
# ============================================================
class StockTakeStartRequest(BaseModel):
    category_filter: Optional[str] = None
    supplier_filter: Optional[str] = None
    notes: Optional[str] = None
    include_zero_stock: bool = True

class StockTakeItemOut(BaseModel):
    id: int
    product_id: int
    batch_id: int
    product_name: Optional[str]
    product_code: Optional[str]
    batch_number: Optional[str]
    expiry_date: Optional[date]
    buying_price: float
    expected_qty: int
    counted_qty: Optional[int]
    variance: Optional[int]
    variance_value: Optional[float]
    notes: Optional[str]
    model_config = ConfigDict(from_attributes=True)

class StockTakeOut(BaseModel):
    id: int
    user_id: int
    user_name: Optional[str] = None
    started_at: datetime
    completed_at: Optional[datetime]
    applied_at: Optional[datetime]
    status: str
    category_filter: Optional[str]
    supplier_filter: Optional[str]
    notes: Optional[str]
    total_items: int
    total_expected_units: int
    total_counted_units: int
    total_variance_units: int
    total_variance_value: float
    items: List[StockTakeItemOut] = []
    model_config = ConfigDict(from_attributes=True)

class StockTakeItemSubmit(BaseModel):
    item_id: int
    counted_qty: int
    notes: Optional[str] = None

class StockTakeSubmitRequest(BaseModel):
    items: List[StockTakeItemSubmit]
    finalize: bool = False