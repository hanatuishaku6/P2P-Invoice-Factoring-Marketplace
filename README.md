# 💰 P2P Invoice Factoring Marketplace

A decentralized marketplace where small businesses can sell their invoices to investors for immediate cash flow, built on Stacks blockchain with Clarity smart contracts.

## 🚀 Overview

This smart contract enables:
- 📋 **Invoice Creation**: Businesses create invoices with due dates and discount rates
- 🏪 **Marketplace Listing**: List invoices for sale at custom prices  
- 💸 **Instant Purchase**: Investors buy invoices with automatic fund transfer
- ⚡ **Auto Settlement**: Automatic payment processing when original debtor pays
- 📈 **Dynamic Discounting**: Time-based discount calculation for fair pricing

## 🛠 Core Functions

### For Businesses (Invoice Sellers)
```clarity
;; Create a new invoice
(create-invoice amount due-blocks discount-rate)

;; List invoice for sale
(list-invoice-for-sale invoice-id sale-price)

;; Settle invoice when debtor pays
(settle-invoice invoice-id)
```

### For Investors (Invoice Buyers)
```clarity
;; Deposit funds to contract
(deposit amount)

;; Buy an invoice
(buy-invoice invoice-id)

;; Withdraw funds
(withdraw amount)
```

### Read-Only Functions
```clarity
;; Get invoice details
(get-invoice invoice-id)

;; Check user balance
(get-user-balance user)

;; Calculate current invoice value with discount
(get-invoice-value invoice-id)
```

## 📊 How It Works

1. **📝 Invoice Creation**: Business creates invoice with original amount, due date, and discount rate
2. **🏷 Listing**: Business lists invoice for sale at desired price (usually discounted)
3. **💰 Investment**: Investor deposits STX and purchases invoice
4. **⏰ Settlement**: When debtor pays, funds are automatically distributed to investor with calculated returns
5. **🔄 Discount Mechanism**: Invoice value decreases over time based on discount rate and blocks remaining

## 💡 Example Usage

```clarity
;; Business creates $1000 invoice due in 1000 blocks with 5% discount rate
(create-invoice u100000 u1000 u500)

;; Business lists invoice for immediate sale at $950
(list-invoice-for-sale u1 u95000)

;; Investor deposits $1000 and buys the invoice
(deposit u100000)
(buy-invoice u1)

;; When debtor pays, business settles the invoice
(settle-invoice u1)
```

## 🔧 Contract States

- **`active`**: Invoice created, not yet for sale
- **`for-sale`**: Invoice listed in marketplace
- **`sold`**: Invoice purchased by investor
- **`settled`**: Invoice paid and closed
- **`defaulted`**: Invoice expired without payment
- **`paused`**: Emergency pause (admin only)

## 📈 Discount Calculation

The contract calculates dynamic discounts based on:
- Original invoice amount
- Configured discount rate (basis points)  
- Time remaining until due date
- Current block height

## 🏗 Project Structure

```
├── contracts/
│   └── P2P-Invoice-Factoring-Marketplace.clar
├── tests/
├── settings/
├── Clarinet.toml
└── README.md
```

## 🚦 Getting Started

1. **Clone Repository**
   ```bash
   git clone <repository-url>
   cd P2P-Invoice-Factoring-Marketplace
   ```

2. **Install Clarinet**
   ```bash
   # Follow Clarinet installation guide
   ```

3. **Deploy Contract**
   ```bash
   clarinet deploy
   ```

4. **Run Tests**
   ```bash
   clarinet test
   ```

## ⚠️ Security Features

- ✅ Owner authorization for admin functions
- ✅ Balance validation before transfers  
- ✅ Invoice state validation
- ✅ Expiration date checking
- ✅ Emergency pause functionality

## 🔮 Future Enhancements

- 📊 Credit scoring integration
- 🏦 Multi-token support  
- 📱 Mobile-friendly interface
- 🔔 Event notifications
- 📋 Invoice batching

---

**Built with ❤️ using Clarity and Stacks blockchain**
