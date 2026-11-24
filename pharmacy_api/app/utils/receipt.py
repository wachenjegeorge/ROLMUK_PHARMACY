from reportlab.lib.pagesizes import letter
from reportlab.lib.units import mm
from reportlab.platypus import SimpleDocTemplate, Paragraph, Spacer, Table, TableStyle
from reportlab.lib.styles import getSampleStyleSheet
from reportlab.lib import colors
import io

# Define a receipt page size: 80mm wide, height variable (use a long strip)
RECEIPT_WIDTH = 80 * mm
RECEIPT_HEIGHT = 200 * mm  # can be adjusted

def generate_receipt_pdf(sale, items, company_name="ROLMUK PHARMACY"):
    buffer = io.BytesIO()
    # Use custom page size
    doc = SimpleDocTemplate(
        buffer,
        pagesize=(RECEIPT_WIDTH, RECEIPT_HEIGHT),
        rightMargin=5 * mm,
        leftMargin=5 * mm,
        topMargin=5 * mm,
        bottomMargin=5 * mm,
    )
    styles = getSampleStyleSheet()
    content = []

    # Header
    content.append(Paragraph(company_name, styles['Title']))
    content.append(Paragraph("Opposite ACK St. Peters Cathedral", styles['Normal']))
    content.append(Paragraph("Tel: 0769 075 728", styles['Normal']))
    content.append(Spacer(1, 6))

    # Sale info
    content.append(Paragraph(f"Invoice: {sale.invoice_no}", styles['Normal']))
    content.append(Paragraph(f"Date: {sale.date.strftime('%Y-%m-%d %H:%M')}", styles['Normal']))
    cashier_name = sale.cashier.username if sale.cashier else 'N/A'
    content.append(Paragraph(f"Cashier: {cashier_name}", styles['Normal']))
    content.append(Paragraph(f"Payment: {sale.payment_method}", styles['Normal']))
    content.append(Spacer(1, 6))

    # Items table
    table_data = [["Item", "Qty", "Total"]]
    for item in items:
        product_name = item.product.name if item.product else f"Product {item.product_id}"
        table_data.append([
            product_name,
            str(item.quantity),
            f"{float(item.price) * item.quantity:.2f}"
        ])
    table = Table(table_data, colWidths=[50 * mm, 15 * mm, 20 * mm])
    table.setStyle(TableStyle([
        ('BACKGROUND', (0,0), (-1,0), colors.grey),
        ('TEXTCOLOR', (0,0), (-1,0), colors.whitesmoke),
        ('ALIGN', (0,0), (-1,-1), 'LEFT'),
        ('FONTNAME', (0,0), (-1,0), 'Helvetica-Bold'),
        ('FONTSIZE', (0,0), (-1,0), 8),
        ('BOTTOMPADDING', (0,0), (-1,0), 4),
        ('BACKGROUND', (0,1), (-1,-1), colors.beige),
        ('GRID', (0,0), (-1,-1), 0.5, colors.black),
        ('FONTSIZE', (0,1), (-1,-1), 8),
    ]))
    content.append(table)
    content.append(Spacer(1, 6))

    # Totals
    subtotal = float(sale.total) - float(sale.vat) + float(sale.discount)
    content.append(Paragraph(f"Subtotal: {subtotal:.2f}", styles['Normal']))
    content.append(Paragraph(f"VAT: {float(sale.vat):.2f}", styles['Normal']))
    content.append(Paragraph(f"Discount: {float(sale.discount):.2f}", styles['Normal']))
    content.append(Paragraph(f"TOTAL: {float(sale.total):.2f}", styles['Title']))
    content.append(Spacer(1, 6))

    # Footer
    content.append(Paragraph("Thank you for choosing us", styles['Normal']))
    content.append(Paragraph("We wish you a quick recovery", styles['Normal']))

    doc.build(content)
    buffer.seek(0)
    return buffer