from sqlalchemy.orm import Session
from .database import SessionLocal, engine, Base
from . import models, auth


def seed():
    # This creates ALL tables defined in models.py,
    # including the new shift_reports table.
    Base.metadata.create_all(bind=engine)

    db = SessionLocal()
    try:
        # ---------- Roles ----------
        roles = {}
        for role_name in ["admin", "pharmacist", "cashier", "agrovet"]:
            role = db.query(models.Role).filter(models.Role.name == role_name).first()
            if not role:
                role = models.Role(name=role_name)
                db.add(role)
                db.flush()
            roles[role_name] = role

        # ---------- Permissions ----------
        permissions = [
            "manage_users",
            "view_products",
            "add_products",
            "edit_products",
            "delete_products",
            "sell_products",
            "view_reports",
            "view_controlled_drugs",
            "manage_backups",
            "manage_agent_transactions",
        ]
        perm_objs = {}
        for perm_name in permissions:
            perm = db.query(models.Permission).filter(models.Permission.name == perm_name).first()
            if not perm:
                perm = models.Permission(name=perm_name)
                db.add(perm)
                db.flush()
            perm_objs[perm_name] = perm

        # ---------- Assign permissions to roles ----------
        roles["admin"].permissions = [perm_objs[p] for p in permissions]
        roles["pharmacist"].permissions = [
            perm_objs[p] for p in [
                "view_products", "add_products", "edit_products",
                "sell_products", "view_reports", "view_controlled_drugs",
            ]
        ]
        roles["agrovet"].permissions = [
            perm_objs[p] for p in [
                "view_products", "add_products", "edit_products",
                "sell_products", "view_reports",
            ]
        ]
        roles["cashier"].permissions = [
            perm_objs[p] for p in [
                "sell_products", "view_products", "view_reports",
                "manage_agent_transactions",
            ]
        ]

        # ---------- Default users ----------
        default_users = [
            ("admin", "admin123", "Administrator", "admin"),
            ("pharmacist", "pharmacist123", "Pharmacist", "pharmacist"),
            ("cashier", "cashier123", "Cashier", "cashier"),
            ("agrovet", "agrovet123", "Agrovet Staff", "agrovet"),
        ]
        for username, password, full_name, role_name in default_users:
            user = db.query(models.User).filter(models.User.username == username).first()
            if not user:
                user = models.User(
                    username=username,
                    password_hash=auth.get_password_hash(password),
                    full_name=full_name,
                    role_id=roles[role_name].id,
                )
                db.add(user)

        # ---------- Drug classes & molecules ----------
        drug_classes = {
            "Analgesics": [
                "Paracetamol", "Ibuprofen", "Diclofenac", "Tramadol", "Morphine",
                "Aspirin", "Celecoxib", "Naproxen", "Codeine", "Pethidine",
                "Meloxicam", "Piroxicam", "Etoricoxib", "Ketoprofen",
            ],
            "Antibiotics": [
                "Amoxicillin", "Ciprofloxacin", "Azithromycin", "Doxycycline",
                "Ceftriaxone", "Gentamicin", "Metronidazole", "Clindamycin",
                "Erythromycin", "Vancomycin", "Meropenem",
                "Piperacillin/Tazobactam", "Cefuroxime", "Cefixime",
                "Ceftazidime", "Levofloxacin", "Moxifloxacin",
                "Nitrofurantoin", "Sulfamethoxazole/Trimethoprim", "Ampicillin",
                "Cloxacillin", "Benzylpenicillin", "Phenoxymethylpenicillin",
            ],
            "Antimalarials": [
                "Artemether/Lumefantrine", "Quinine",
                "Dihydroartemisinin/Piperaquine", "Chloroquine", "Primaquine",
                "Mefloquine", "Atovaquone/Proguanil", "Artesunate",
                "Amodiaquine", "Sulfadoxine/Pyrimethamine",
            ],
            "Antihistamines": [
                "Cetirizine", "Loratadine", "Chlorpheniramine", "Promethazine",
                "Fexofenadine", "Desloratadine", "Levocetirizine",
                "Cyproheptadine", "Hydroxyzine",
            ],
            "Antacids": [
                "Omeprazole", "Ranitidine", "Esomeprazole",
                "Magnesium Trisilicate", "Aluminium Hydroxide",
                "Calcium Carbonate", "Sodium Bicarbonate", "Pantoprazole",
                "Lansoprazole",
            ],
            "Antifungals": [
                "Fluconazole", "Clotrimazole", "Ketoconazole", "Miconazole",
                "Itraconazole", "Amphotericin B", "Nystatin", "Griseofulvin",
                "Caspofungin",
            ],
            "Antivirals": [
                "Acyclovir", "Zidovudine", "Lamivudine", "Oseltamivir",
                "Tenofovir", "Efavirenz", "Nevirapine", "Lopinavir/Ritonavir",
                "Darunavir", "Raltegravir", "Sofosbuvir", "Ribavirin",
                "Valacyclovir", "Famciclovir",
            ],
            "Anthelmintics": [
                "Albendazole", "Mebendazole", "Praziquantel", "Ivermectin",
                "Pyrantel Pamoate", "Niclosamide", "Diethylcarbamazine",
            ],
            "Corticosteroids": [
                "Prednisolone", "Dexamethasone", "Hydrocortisone",
                "Methylprednisolone", "Betamethasone", "Triamcinolone",
                "Fluticasone", "Budesonide",
            ],
            "NSAIDs": [
                "Ibuprofen", "Diclofenac", "Naproxen", "Celecoxib",
                "Meloxicam", "Piroxicam", "Etoricoxib", "Ketoprofen",
                "Indomethacin",
            ],
            "Cardiovascular": [
                "Amlodipine", "Atenolol", "Losartan", "Enalapril",
                "Furosemide", "Atorvastatin", "Simvastatin",
                "Hydrochlorothiazide", "Nifedipine", "Captopril", "Valsartan",
                "Metoprolol", "Propranolol", "Digoxin",
                "Isosorbide Dinitrate", "Spironolactone", "Clopidogrel",
                "Warfarin",
            ],
            "Diabetes": [
                "Metformin", "Glibenclamide", "Insulin", "Gliclazide",
                "Glimepiride", "Pioglitazone", "Sitagliptin", "Dapagliflozin",
                "Empagliflozin", "Liraglutide",
            ],
            "Respiratory": [
                "Salbutamol", "Beclomethasone", "Montelukast", "Theophylline",
                "Ipratropium Bromide", "Budesonide", "Formoterol",
                "Tiotropium", "Fluticasone/Salmeterol",
            ],
            "Dermatological (Creams)": [
                "Betamethasone", "Clobetasol", "Miconazole", "Hydrocortisone",
                "Silver Sulfadiazine", "Calamine", "Fusidic Acid",
                "Ketoconazole", "Clotrimazole", "Mupirocin", "Tretinoin",
                "Benzoyl Peroxide",
            ],
            "Eye/Ear Drops": [
                "Ciprofloxacin Eye Drops", "Dexamethasone Eye Drops",
                "Chloramphenicol Eye Drops", "Otosporin Ear Drops",
                "Timolol Eye Drops", "Latanoprost Eye Drops",
                "Tobramycin Eye Drops", "Ofloxacin Eye Drops",
            ],
            "Injectables": [
                "Ceftriaxone Injection", "Gentamicin Injection",
                "Insulin Injection", "Hydrocortisone Injection",
                "Adrenaline Injection", "Diclofenac Injection",
                "Morphine Injection", "Tramadol Injection",
                "Dexamethasone Injection", "Vitamin K Injection",
                "Oxytocin Injection", "Ergometrine Injection",
                "Ampicillin Injection", "Cloxacillin Injection",
                "Metronidazole Injection", "Quinine Injection",
            ],
            "Vaccines": [
                "BCG", "Hepatitis B", "Tetanus Toxoid", "HPV",
                "Measles-Rubella", "Polio", "Pneumococcal", "Rotavirus",
                "Influenza", "COVID-19",
            ],
            "Vitamins & Supplements": [
                "Vitamin C", "Vitamin B Complex", "Folic Acid", "Iron",
                "Calcium", "Zinc", "Vitamin D", "Vitamin A",
                "Multivitamin", "Omega-3",
            ],
            "Gastrointestinal": [
                "Omeprazole", "Loperamide", "Bisacodyl", "Domperidone",
                "Oral Rehydration Salts", "Lactulose", "Mesalazine",
                "Sulfasalazine", "Hyoscine Butylbromide", "Metoclopramide",
            ],
            "Psychiatric": [
                "Amitriptyline", "Fluoxetine", "Sertraline", "Diazepam",
                "Lorazepam", "Haloperidol", "Chlorpromazine", "Risperidone",
                "Olanzapine", "Carbamazepine", "Sodium Valproate",
            ],
            "Anti-Tuberculosis": [
                "Isoniazid", "Rifampicin", "Ethambutol", "Pyrazinamide",
                "Streptomycin", "Levofloxacin", "Moxifloxacin",
            ],
            "Anticoagulants": [
                "Warfarin", "Heparin", "Enoxaparin", "Rivaroxaban",
                "Apixaban",
            ],
            "Diuretics": [
                "Furosemide", "Hydrochlorothiazide", "Spironolactone",
                "Mannitol", "Indapamide",
            ],
            "Anticonvulsants": [
                "Phenytoin", "Carbamazepine", "Sodium Valproate",
                "Lamotrigine", "Levetiracetam", "Gabapentin",
            ],
            "Muscle Relaxants": [
                "Baclofen", "Tizanidine", "Methocarbamol", "Orphenadrine",
            ],
        }

        for class_name, molecules in drug_classes.items():
            db_class = db.query(models.DrugClass).filter(
                models.DrugClass.name == class_name
            ).first()
            if not db_class:
                db_class = models.DrugClass(name=class_name)
                db.add(db_class)
                db.flush()
            for mol_name in molecules:
                exists = db.query(models.DrugMolecule).filter(
                    models.DrugMolecule.class_id == db_class.id,
                    models.DrugMolecule.name == mol_name,
                ).first()
                if not exists:
                    db.add(models.DrugMolecule(
                        class_id=db_class.id,
                        name=mol_name,
                    ))

        db.commit()
        print("✅ Seed completed: roles, permissions, users, drug classes, molecules, and shift_reports table created")

    finally:
        db.close()


if __name__ == "__main__":
    seed()