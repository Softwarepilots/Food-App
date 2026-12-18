Here are test values for the restaurant app's **Restaurant Setup** screen. They all pass the server's checks. Each owner account can create **one** restaurant only, so register a new owner for each set.

### Set 1: Spice Garden
| Field | Value |
|---|---|
| Restaurant name | Spice Garden |
| Description | South Indian tiffin and meals |
| Address | 12 Bharathiyar Street, Near Bus Stand |
| City | Karaikal |
| Latitude | 10.9254 |
| Longitude | 79.8380 |
| PAN number | ABCDE1234F |
| FSSAI number | 12345678901234 |
| Shop licence number | KKL/2026/101 |
| GST number | 34ABCDE1234F1Z5 |

### Set 2: Biryani House
| Field | Value |
|---|---|
| Restaurant name | Biryani House |
| Description | Dum biryani, kebabs and Chettinad curries |
| Address | 45 Thomas Arul Street |
| City | Karaikal |
| Latitude | 10.9230 |
| Longitude | 79.8352 |
| PAN number | PQRST6789K |
| FSSAI number | 23456789012345 |
| Shop licence number | KKL/2026/102 |
| GST number | *(leave empty, it's optional)* |

### Set 3: Sea Breeze Cafe
| Field | Value |
|---|---|
| Restaurant name | Sea Breeze Cafe |
| Description | Burgers, pizza, shakes and desserts |
| Address | 3 Beach Road, Karaikal Beach |
| City | Karaikal |
| Latitude | 10.9168 |
| Longitude | 79.8501 |
| PAN number | LMNOP4321Q |
| FSSAI number | 34567890123456 |
| Shop licence number | KKL/2026/103 |
| GST number | 34LMNOP4321Q1Z9 |

### Owner accounts to register first (Register screen)
| Email | Phone | Name | Password |
|---|---|---|---|
| owner1@garuda.test | +919800000101 | Ravi Kumar | Owner@1234 |
| owner2@garuda.test | +919800000102 | Meena S | Owner@1234 |
| owner3@garuda.test | +919800000103 | Arun Raj | Owner@1234 |

**Format rules, if you make your own:**
- **PAN:** 5 capital letters, 4 digits, 1 capital letter (`ABCDE1234F`).
- **FSSAI:** exactly 14 digits.
- **GST:** 15 characters: 2 digits, the PAN, 1 digit, then `Z`, then 1 letter or digit. It's optional.
- **Latitude and longitude:** the values above are real Karaikal points. Earlier, Tech-bite got latitude 76 and longitude 66, which is in the Arctic.
- **Password:** at least 8 characters.

**After setup:** each restaurant starts **pending**. Approve it in the admin app (Restaurants, then Approve) before customers can see it. Then set business hours and turn on "Accepting orders" so it shows as open.