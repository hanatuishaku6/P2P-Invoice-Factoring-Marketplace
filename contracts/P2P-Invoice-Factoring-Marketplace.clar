(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u1001))
(define-constant ERR_INVOICE_NOT_FOUND (err u1002))
(define-constant ERR_INVOICE_NOT_FOR_SALE (err u1003))
(define-constant ERR_INSUFFICIENT_FUNDS (err u1004))
(define-constant ERR_INVOICE_EXPIRED (err u1005))
(define-constant ERR_INVOICE_ALREADY_SETTLED (err u1006))
(define-constant ERR_INVALID_AMOUNT (err u1007))

(define-data-var next-invoice-id uint u1)

(define-map invoices uint {
    seller: principal,
    original-amount: uint,
    due-block: uint,
    discount-rate: uint,
    status: (string-ascii 20),
    buyer: (optional principal),
    sale-price: uint
})

(define-map user-balances principal uint)

(define-public (deposit (amount uint))
    (let ((current-balance (default-to u0 (map-get? user-balances tx-sender))))
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (map-set user-balances tx-sender (+ current-balance amount))
        (ok amount)
    )
)

(define-public (withdraw (amount uint))
    (let ((current-balance (default-to u0 (map-get? user-balances tx-sender))))
        (asserts! (>= current-balance amount) ERR_INSUFFICIENT_FUNDS)
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
        (map-set user-balances tx-sender (- current-balance amount))
        (ok amount)
    )
)

(define-public (create-invoice (amount uint) (due-blocks uint) (discount-rate uint))
    (let ((invoice-id (var-get next-invoice-id)))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        (asserts! (> due-blocks u0) ERR_INVALID_AMOUNT)
        (asserts! (<= discount-rate u10000) ERR_INVALID_AMOUNT)
        (map-set invoices invoice-id {
            seller: tx-sender,
            original-amount: amount,
            due-block: (+ stacks-block-height due-blocks),
            discount-rate: discount-rate,
            status: "active",
            buyer: none,
            sale-price: u0
        })
        (var-set next-invoice-id (+ invoice-id u1))
        (ok invoice-id)
    )
)

(define-public (list-invoice-for-sale (invoice-id uint) (sale-price uint))
    (let ((invoice-data (unwrap! (map-get? invoices invoice-id) ERR_INVOICE_NOT_FOUND)))
        (asserts! (is-eq (get seller invoice-data) tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status invoice-data) "active") ERR_INVOICE_NOT_FOR_SALE)
        (asserts! (> sale-price u0) ERR_INVALID_AMOUNT)
        (map-set invoices invoice-id (merge invoice-data {
            status: "for-sale",
            sale-price: sale-price
        }))
        (ok true)
    )
)

(define-public (buy-invoice (invoice-id uint))
    (let (
        (invoice-data (unwrap! (map-get? invoices invoice-id) ERR_INVOICE_NOT_FOUND))
        (buyer-balance (default-to u0 (map-get? user-balances tx-sender)))
        (seller-balance (default-to u0 (map-get? user-balances (get seller invoice-data))))
    )
        (asserts! (is-eq (get status invoice-data) "for-sale") ERR_INVOICE_NOT_FOR_SALE)
        (asserts! (< stacks-block-height (get due-block invoice-data)) ERR_INVOICE_EXPIRED)
        (asserts! (>= buyer-balance (get sale-price invoice-data)) ERR_INSUFFICIENT_FUNDS)
        
        (map-set user-balances tx-sender (- buyer-balance (get sale-price invoice-data)))
        (map-set user-balances (get seller invoice-data) (+ seller-balance (get sale-price invoice-data)))
        
        (map-set invoices invoice-id (merge invoice-data {
            status: "sold",
            buyer: (some tx-sender)
        }))
        (ok true)
    )
)

(define-public (settle-invoice (invoice-id uint))
    (let (
        (invoice-data (unwrap! (map-get? invoices invoice-id) ERR_INVOICE_NOT_FOUND))
        (current-discount (calculate-current-discount invoice-id))
        (settlement-amount (- (get original-amount invoice-data) current-discount))
        (buyer (unwrap! (get buyer invoice-data) ERR_NOT_AUTHORIZED))
        (buyer-balance (default-to u0 (map-get? user-balances buyer)))
    )
        (asserts! (is-eq (get status invoice-data) "sold") ERR_INVOICE_ALREADY_SETTLED)
        (asserts! (>= settlement-amount u0) ERR_INVALID_AMOUNT)
        
        (try! (stx-transfer? settlement-amount tx-sender (as-contract tx-sender)))
        (map-set user-balances buyer (+ buyer-balance settlement-amount))
        
        (map-set invoices invoice-id (merge invoice-data {
            status: "settled"
        }))
        (ok settlement-amount)
    )
)

(define-public (force-settle-expired (invoice-id uint))
    (let (
        (invoice-data (unwrap! (map-get? invoices invoice-id) ERR_INVOICE_NOT_FOUND))
        (buyer (unwrap! (get buyer invoice-data) ERR_NOT_AUTHORIZED))
    )
        (asserts! (is-eq (get status invoice-data) "sold") ERR_INVOICE_ALREADY_SETTLED)
        (asserts! (>= stacks-block-height (get due-block invoice-data)) ERR_INVOICE_NOT_FOUND)
        (asserts! (or (is-eq tx-sender buyer) (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
        
        (map-set invoices invoice-id (merge invoice-data {
            status: "defaulted"
        }))
        (ok true)
    )
)

(define-read-only (get-invoice (invoice-id uint))
    (map-get? invoices invoice-id)
)

(define-read-only (get-user-balance (user principal))
    (default-to u0 (map-get? user-balances user))
)

(define-read-only (calculate-current-discount (invoice-id uint))
    (let (
        (invoice-data (unwrap! (map-get? invoices invoice-id) u0))
        (blocks-remaining (if (> (get due-block invoice-data) stacks-block-height)
                            (- (get due-block invoice-data) stacks-block-height)
                            u0))
        (total-blocks (- (get due-block invoice-data) stacks-block-height))
        (time-factor (if (> total-blocks u0) (/ (* blocks-remaining u10000) total-blocks) u0))
    )
        (/ (* (get original-amount invoice-data) (get discount-rate invoice-data) (- u10000 time-factor)) u100000000)
    )
)

(define-read-only (get-invoice-value (invoice-id uint))
    (let (
        (invoice-data (unwrap! (map-get? invoices invoice-id) u0))
        (discount (calculate-current-discount invoice-id))
    )
        (- (get original-amount invoice-data) discount)
    )
)

(define-read-only (get-next-invoice-id)
    (var-get next-invoice-id)
)

(define-public (emergency-pause (invoice-id uint))
    (let ((invoice-data (unwrap! (map-get? invoices invoice-id) ERR_INVOICE_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (map-set invoices invoice-id (merge invoice-data {
            status: "paused"
        }))
        (ok true)
    )
)


(define-map seller-reputation principal {
    total-invoices: uint,
    settled-invoices: uint,
    defaulted-invoices: uint,
    total-volume: uint,
    settled-volume: uint,
    last-activity-block: uint
})

(define-read-only (get-seller-reputation (seller principal))
    (default-to {
        total-invoices: u0,
        settled-invoices: u0,
        defaulted-invoices: u0,
        total-volume: u0,
        settled-volume: u0,
        last-activity-block: u0
    } (map-get? seller-reputation seller))
)

(define-read-only (calculate-reputation-score (seller principal))
    (let (
        (rep-data (get-seller-reputation seller))
        (total (get total-invoices rep-data))
        (settled (get settled-invoices rep-data))
        (defaulted (get defaulted-invoices rep-data))
    )
        (if (is-eq total u0)
            u0
            (let (
                (success-rate (/ (* settled u10000) total))
                (default-penalty (/ (* defaulted u2000) total))
                (volume-bonus (if (> (get settled-volume rep-data) u1000000) u500 u0))
                (recency-bonus (if (> (get last-activity-block rep-data) (- stacks-block-height u4320)) u300 u0))
            )
                (if (>= success-rate default-penalty)
                    (+ (- success-rate default-penalty) volume-bonus recency-bonus)
                    u0
                )
            )
        )
    )
)

(define-private (update-reputation-on-create (seller principal) (amount uint))
    (let (
        (current-rep (get-seller-reputation seller))
        (new-total (+ (get total-invoices current-rep) u1))
        (new-volume (+ (get total-volume current-rep) amount))
    )
        (map-set seller-reputation seller (merge current-rep {
            total-invoices: new-total,
            total-volume: new-volume,
            last-activity-block: stacks-block-height
        }))
    )
)

(define-private (update-reputation-on-settle (seller principal) (amount uint))
    (let (
        (current-rep (get-seller-reputation seller))
        (new-settled (+ (get settled-invoices current-rep) u1))
        (new-settled-volume (+ (get settled-volume current-rep) amount))
    )
        (map-set seller-reputation seller (merge current-rep {
            settled-invoices: new-settled,
            settled-volume: new-settled-volume,
            last-activity-block: stacks-block-height
        }))
    )
)

(define-private (update-reputation-on-default (seller principal))
    (let (
        (current-rep (get-seller-reputation seller))
        (new-defaulted (+ (get defaulted-invoices current-rep) u1))
    )
        (map-set seller-reputation seller (merge current-rep {
            defaulted-invoices: new-defaulted,
            last-activity-block: stacks-block-height
        }))
    )
)


(define-map invoice-bids {invoice-id: uint, bidder: principal} {
    bid-amount: uint,
    bid-block: uint,
    status: (string-ascii 10)
})

(define-map highest-bid uint {
    bidder: principal,
    amount: uint
})

(define-constant ERR_BID_TOO_LOW (err u1008))
(define-constant ERR_BID_NOT_FOUND (err u1009))
(define-constant ERR_CANNOT_BID_OWN_INVOICE (err u1010))

(define-public (place-bid (invoice-id uint) (bid-amount uint))
    (let (
        (invoice-data (unwrap! (map-get? invoices invoice-id) ERR_INVOICE_NOT_FOUND))
        (bidder-balance (default-to u0 (map-get? user-balances tx-sender)))
        (current-highest (map-get? highest-bid invoice-id))
    )
        (asserts! (is-eq (get status invoice-data) "for-sale") ERR_INVOICE_NOT_FOR_SALE)
        (asserts! (not (is-eq tx-sender (get seller invoice-data))) ERR_CANNOT_BID_OWN_INVOICE)
        (asserts! (>= bidder-balance bid-amount) ERR_INSUFFICIENT_FUNDS)
        (asserts! (> bid-amount u0) ERR_INVALID_AMOUNT)
        (asserts! 
            (match current-highest
                existing-bid (> bid-amount (get amount existing-bid))
                true
            )
            ERR_BID_TOO_LOW
        )
        
        (map-set invoice-bids {invoice-id: invoice-id, bidder: tx-sender} {
            bid-amount: bid-amount,
            bid-block: stacks-block-height,
            status: "active"
        })
        
        (map-set highest-bid invoice-id {
            bidder: tx-sender,
            amount: bid-amount
        })
        
        (ok true)
    )
)

(define-public (accept-bid (invoice-id uint) (bidder principal))
    (let (
        (invoice-data (unwrap! (map-get? invoices invoice-id) ERR_INVOICE_NOT_FOUND))
        (bid-data (unwrap! (map-get? invoice-bids {invoice-id: invoice-id, bidder: bidder}) ERR_BID_NOT_FOUND))
        (bidder-balance (default-to u0 (map-get? user-balances bidder)))
        (seller-balance (default-to u0 (map-get? user-balances tx-sender)))
    )
        (asserts! (is-eq (get seller invoice-data) tx-sender) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status invoice-data) "for-sale") ERR_INVOICE_NOT_FOR_SALE)
        (asserts! (is-eq (get status bid-data) "active") ERR_BID_NOT_FOUND)
        (asserts! (>= bidder-balance (get bid-amount bid-data)) ERR_INSUFFICIENT_FUNDS)
        
        (map-set user-balances bidder (- bidder-balance (get bid-amount bid-data)))
        (map-set user-balances tx-sender (+ seller-balance (get bid-amount bid-data)))
        
        (map-set invoices invoice-id (merge invoice-data {
            status: "sold",
            buyer: (some bidder),
            sale-price: (get bid-amount bid-data)
        }))
        
        (map-set invoice-bids {invoice-id: invoice-id, bidder: bidder} 
            (merge bid-data {status: "accepted"}))
        
        (ok (get bid-amount bid-data))
    )
)

(define-public (cancel-bid (invoice-id uint))
    (let (
        (bid-data (unwrap! (map-get? invoice-bids {invoice-id: invoice-id, bidder: tx-sender}) ERR_BID_NOT_FOUND))
    )
        (asserts! (is-eq (get status bid-data) "active") ERR_BID_NOT_FOUND)
        (map-set invoice-bids {invoice-id: invoice-id, bidder: tx-sender}
            (merge bid-data {status: "cancelled"}))
        (ok true)
    )
)

(define-read-only (get-bid (invoice-id uint) (bidder principal))
    (map-get? invoice-bids {invoice-id: invoice-id, bidder: bidder})
)

(define-read-only (get-highest-bid (invoice-id uint))
    (map-get? highest-bid invoice-id)
)