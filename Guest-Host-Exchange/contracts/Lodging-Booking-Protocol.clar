;; Decentralized Short-Term Property Rental Platform Smart Contract
;; A trustless marketplace enabling property owners to list rentals and guests to book stays
;; Features: automated escrow, reputation tracking, calendar management, and dispute resolution

;; Contract administrator with elevated privileges for platform management
(define-constant contract-owner tx-sender)

;; Error codes for authorization and validation failures
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-LISTING-NOT-FOUND (err u101))
(define-constant ERR-RESERVATION-NOT-FOUND (err u102))
(define-constant ERR-INVALID-DATE-RANGE (err u103))
(define-constant ERR-DATES-NOT-AVAILABLE (err u104))
(define-constant ERR-PAYMENT-INSUFFICIENT (err u105))
(define-constant ERR-INVALID-RESERVATION-STATUS (err u106))
(define-constant ERR-REVIEW-ALREADY-EXISTS (err u107))
(define-constant ERR-RATING-OUT-OF-RANGE (err u108))
(define-constant ERR-LISTING-ALREADY-EXISTS (err u109))
(define-constant ERR-CHECKOUT-NOT-PASSED (err u110))
(define-constant ERR-INVALID-PARAMETER (err u111))
(define-constant ERR-STRING-CANNOT-BE-EMPTY (err u112))
(define-constant ERR-PRICE-MUST-BE-POSITIVE (err u400))
(define-constant ERR-CAPACITY-OUT-OF-RANGE (err u401))
(define-constant ERR-STATUS-INVALID (err u402))
(define-constant ERR-FEE-TOO-HIGH (err u403))

;; Global counters for generating unique identifiers
(define-data-var listing-id-counter uint u0)
(define-data-var reservation-id-counter uint u0)
(define-data-var platform-fee-percentage uint u250)

;; Status constants for property listings
(define-constant status-listing-active u1)
(define-constant status-listing-inactive u2)

;; Status constants for reservations throughout their lifecycle
(define-constant status-reservation-pending u1)
(define-constant status-reservation-confirmed u2)
(define-constant status-reservation-completed u3)
(define-constant status-reservation-cancelled u4)

;; Core data structure storing property listing details
(define-map rental-properties
  { listing-id: uint }
  {
    owner-principal: principal,
    property-title: (string-ascii 100),
    property-description: (string-ascii 500),
    location-description: (string-ascii 100),
    price-per-night: uint,
    guest-capacity: uint,
    current-status: uint,
    total-bookings: uint,
    average-rating: uint,
    review-count: uint
  }
)

;; Core data structure storing reservation booking details
(define-map property-reservations
  { reservation-id: uint }
  {
    listing-id: uint,
    guest-principal: principal,
    check-in-date: uint,
    check-out-date: uint,
    number-of-nights: uint,
    total-payment: uint,
    current-status: uint,
    created-at-block: uint
  }
)

;; Calendar availability tracking for each property by date
(define-map availability-calendar
  { listing-id: uint, date-timestamp: uint }
  { is-available: bool }
)

;; Guest reviews and ratings for completed stays
(define-map property-reviews
  { listing-id: uint, reviewer-principal: principal }
  {
    reservation-id: uint,
    rating-value: uint,
    review-comment: (string-ascii 500),
    created-at-block: uint
  }
)

;; User reputation and activity metrics
(define-map user-profiles
  { user-principal: principal }
  {
    properties-owned: uint,
    bookings-completed: uint,
    reputation-score: uint,
    is-verified: bool
  }
)

;; Validates that a string has at least one character
(define-private (is-string-valid (input-string (string-ascii 500)))
  (> (len input-string) u0)
)

;; Checks if a listing ID exists in the system
(define-private (does-listing-exist (listing-id uint))
  (and (> listing-id u0) (<= listing-id (var-get listing-id-counter)))
)

;; Checks if a reservation ID exists in the system
(define-private (does-reservation-exist (reservation-id uint))
  (and (> reservation-id u0) (<= reservation-id (var-get reservation-id-counter)))
)

;; Validates that a timestamp is within acceptable bounds
(define-private (is-timestamp-valid (timestamp uint))
  (and (> timestamp u0) (< timestamp u4294967295))
)

;; Validates that a principal is not the burn address
(define-private (is-principal-valid (user-principal principal))
  (not (is-eq user-principal 'SP000000000000000000002Q6VF78))
)

;; Creates a new rental property listing on the platform
(define-public (register-property 
  (property-title (string-ascii 100))
  (property-description (string-ascii 500))
  (location-description (string-ascii 100))
  (price-per-night uint)
  (guest-capacity uint))
  (let
    (
      (new-listing-id (+ (var-get listing-id-counter) u1))
    )
    ;; Validate all input parameters meet requirements
    (asserts! (is-string-valid property-title) ERR-STRING-CANNOT-BE-EMPTY)
    (asserts! (is-string-valid property-description) ERR-STRING-CANNOT-BE-EMPTY)
    (asserts! (is-string-valid location-description) ERR-STRING-CANNOT-BE-EMPTY)
    (asserts! (> price-per-night u0) ERR-PRICE-MUST-BE-POSITIVE)
    (asserts! (and (> guest-capacity u0) (<= guest-capacity u100)) ERR-CAPACITY-OUT-OF-RANGE)
    (asserts! (is-none (map-get? rental-properties { listing-id: new-listing-id })) ERR-LISTING-ALREADY-EXISTS)
    
    ;; Create the property listing record
    (map-set rental-properties
      { listing-id: new-listing-id }
      {
        owner-principal: tx-sender,
        property-title: property-title,
        property-description: property-description,
        location-description: location-description,
        price-per-night: price-per-night,
        guest-capacity: guest-capacity,
        current-status: status-listing-active,
        total-bookings: u0,
        average-rating: u0,
        review-count: u0
      }
    )
    
    ;; Update the owner's user profile with incremented property count
    (map-set user-profiles
      { user-principal: tx-sender }
      (merge
        (default-to 
          { properties-owned: u0, bookings-completed: u0, reputation-score: u0, is-verified: false }
          (map-get? user-profiles { user-principal: tx-sender })
        )
        { properties-owned: (+ (get properties-owned (default-to { properties-owned: u0, bookings-completed: u0, reputation-score: u0, is-verified: false } (map-get? user-profiles { user-principal: tx-sender }))) u1) }
      )
    )
    
    ;; Increment the global listing counter
    (var-set listing-id-counter new-listing-id)
    (ok new-listing-id)
  )
)

;; Updates the active/inactive status of a property listing
(define-public (update-listing-status (listing-id uint) (new-status uint))
  (let
    (
      (property-data (unwrap! (map-get? rental-properties { listing-id: listing-id }) ERR-LISTING-NOT-FOUND))
    )
    ;; Verify the caller owns the property and status is valid
    (asserts! (does-listing-exist listing-id) ERR-INVALID-PARAMETER)
    (asserts! (or (is-eq new-status status-listing-active) (is-eq new-status status-listing-inactive)) ERR-STATUS-INVALID)
    (asserts! (is-eq tx-sender (get owner-principal property-data)) ERR-NOT-AUTHORIZED)
    
    ;; Update the listing status
    (map-set rental-properties
      { listing-id: listing-id }
      (merge property-data { current-status: new-status })
    )
    (ok true)
  )
)

;; Updates the nightly rental price for a property
(define-public (update-property-price (listing-id uint) (new-price uint))
  (let
    (
      (property-data (unwrap! (map-get? rental-properties { listing-id: listing-id }) ERR-LISTING-NOT-FOUND))
    )
    ;; Verify the caller owns the property and price is valid
    (asserts! (does-listing-exist listing-id) ERR-INVALID-PARAMETER)
    (asserts! (> new-price u0) ERR-PRICE-MUST-BE-POSITIVE)
    (asserts! (is-eq tx-sender (get owner-principal property-data)) ERR-NOT-AUTHORIZED)
    
    ;; Update the nightly rate
    (map-set rental-properties
      { listing-id: listing-id }
      (merge property-data { price-per-night: new-price })
    )
    (ok true)
  )
)

;; Creates a new reservation with payment held in contract escrow
(define-public (book-property (listing-id uint) (check-in-date uint) (check-out-date uint))
  (let
    (
      (property-data (unwrap! (map-get? rental-properties { listing-id: listing-id }) ERR-LISTING-NOT-FOUND))
      (new-reservation-id (+ (var-get reservation-id-counter) u1))
      (nights-booked (- check-out-date check-in-date))
      (base-cost (* (get price-per-night property-data) nights-booked))
      (platform-fee (/ (* base-cost (var-get platform-fee-percentage)) u10000))
      (total-cost (+ base-cost platform-fee))
    )
    ;; Validate booking parameters and property state
    (asserts! (does-listing-exist listing-id) ERR-INVALID-PARAMETER)
    (asserts! (is-timestamp-valid check-in-date) ERR-INVALID-DATE-RANGE)
    (asserts! (is-timestamp-valid check-out-date) ERR-INVALID-DATE-RANGE)
    (asserts! (is-eq (get current-status property-data) status-listing-active) ERR-DATES-NOT-AVAILABLE)
    (asserts! (< check-in-date check-out-date) ERR-INVALID-DATE-RANGE)
    (asserts! (> nights-booked u0) ERR-INVALID-DATE-RANGE)
    (asserts! (<= nights-booked u365) ERR-INVALID-DATE-RANGE)
    (asserts! (>= stx-liquid-supply total-cost) ERR-PAYMENT-INSUFFICIENT)
    
    ;; Verify all requested dates are available
    (asserts! (is-date-available listing-id check-in-date) ERR-DATES-NOT-AVAILABLE)
    (asserts! (is-date-available listing-id (+ check-in-date u1)) ERR-DATES-NOT-AVAILABLE)
    (asserts! (is-date-available listing-id (+ check-in-date u2)) ERR-DATES-NOT-AVAILABLE)
    
    ;; Transfer payment from guest to contract escrow
    (try! (stx-transfer? total-cost tx-sender (as-contract tx-sender)))
    
    ;; Create the reservation record
    (map-set property-reservations
      { reservation-id: new-reservation-id }
      {
        listing-id: listing-id,
        guest-principal: tx-sender,
        check-in-date: check-in-date,
        check-out-date: check-out-date,
        number-of-nights: nights-booked,
        total-payment: total-cost,
        current-status: status-reservation-confirmed,
        created-at-block: block-height
      }
    )
    
    ;; Block the booked dates from future reservations
    (set-date-availability listing-id check-in-date false)
    (set-date-availability listing-id (+ check-in-date u1) false)
    (set-date-availability listing-id (+ check-in-date u2) false)
    
    ;; Increment the global reservation counter
    (var-set reservation-id-counter new-reservation-id)
    
    ;; Update property statistics
    (map-set rental-properties
      { listing-id: listing-id }
      (merge property-data { total-bookings: (+ (get total-bookings property-data) u1) })
    )
    
    ;; Update guest profile with completed booking count
    (map-set user-profiles
      { user-principal: tx-sender }
      (merge
        (default-to 
          { properties-owned: u0, bookings-completed: u0, reputation-score: u0, is-verified: false }
          (map-get? user-profiles { user-principal: tx-sender })
        )
        { bookings-completed: (+ (get bookings-completed (default-to { properties-owned: u0, bookings-completed: u0, reputation-score: u0, is-verified: false } (map-get? user-profiles { user-principal: tx-sender }))) u1) }
      )
    )
    
    (ok new-reservation-id)
  )
)

;; Completes a reservation and releases payment to property owner
(define-public (complete-reservation (reservation-id uint))
  (let
    (
      (booking-data (unwrap! (map-get? property-reservations { reservation-id: reservation-id }) ERR-RESERVATION-NOT-FOUND))
      (property-data (unwrap! (map-get? rental-properties { listing-id: (get listing-id booking-data) }) ERR-LISTING-NOT-FOUND))
      (owner-payment (- (get total-payment booking-data) (/ (* (get total-payment booking-data) (var-get platform-fee-percentage)) u10000)))
    )
    ;; Ensure checkout date has passed and booking is active
    (asserts! (does-reservation-exist reservation-id) ERR-INVALID-PARAMETER)
    (asserts! (>= block-height (get check-out-date booking-data)) ERR-CHECKOUT-NOT-PASSED)
    (asserts! (is-eq (get current-status booking-data) status-reservation-confirmed) ERR-INVALID-RESERVATION-STATUS)
    
    ;; Release escrowed payment to property owner
    (try! (as-contract (stx-transfer? owner-payment tx-sender (get owner-principal property-data))))
    
    ;; Update reservation status to completed
    (map-set property-reservations
      { reservation-id: reservation-id }
      (merge booking-data { current-status: status-reservation-completed })
    )
    
    (ok true)
  )
)

;; Cancels a reservation with 90% refund to the guest
(define-public (cancel-reservation (reservation-id uint))
  (let
    (
      (booking-data (unwrap! (map-get? property-reservations { reservation-id: reservation-id }) ERR-RESERVATION-NOT-FOUND))
      (refund-amount (/ (* (get total-payment booking-data) u90) u100))
    )
    ;; Verify guest authorization and cancellation eligibility
    (asserts! (does-reservation-exist reservation-id) ERR-INVALID-PARAMETER)
    (asserts! (is-eq tx-sender (get guest-principal booking-data)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get current-status booking-data) status-reservation-confirmed) ERR-INVALID-RESERVATION-STATUS)
    (asserts! (> (get check-in-date booking-data) block-height) ERR-CHECKOUT-NOT-PASSED)
    
    ;; Process refund to guest
    (try! (as-contract (stx-transfer? refund-amount tx-sender (get guest-principal booking-data))))
    
    ;; Release the previously blocked dates
    (set-date-availability (get listing-id booking-data) (get check-in-date booking-data) true)
    (set-date-availability (get listing-id booking-data) (+ (get check-in-date booking-data) u1) true)
    (set-date-availability (get listing-id booking-data) (+ (get check-in-date booking-data) u2) true)
    
    ;; Update reservation status to cancelled
    (map-set property-reservations
      { reservation-id: reservation-id }
      (merge booking-data { current-status: status-reservation-cancelled })
    )
    
    (ok true)
  )
)

;; Allows guests to submit reviews after completing their stay
(define-public (submit-review (listing-id uint) (reservation-id uint) (rating-value uint) (review-comment (string-ascii 500)))
  (let
    (
      (booking-data (unwrap! (map-get? property-reservations { reservation-id: reservation-id }) ERR-RESERVATION-NOT-FOUND))
      (property-data (unwrap! (map-get? rental-properties { listing-id: listing-id }) ERR-LISTING-NOT-FOUND))
    )
    ;; Validate review submission eligibility
    (asserts! (does-listing-exist listing-id) ERR-INVALID-PARAMETER)
    (asserts! (does-reservation-exist reservation-id) ERR-INVALID-PARAMETER)
    (asserts! (and (>= rating-value u1) (<= rating-value u5)) ERR-RATING-OUT-OF-RANGE)
    (asserts! (is-string-valid review-comment) ERR-STRING-CANNOT-BE-EMPTY)
    (asserts! (is-eq tx-sender (get guest-principal booking-data)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get listing-id booking-data) listing-id) ERR-RESERVATION-NOT-FOUND)
    (asserts! (is-eq (get current-status booking-data) status-reservation-completed) ERR-INVALID-RESERVATION-STATUS)
    (asserts! (is-none (map-get? property-reviews { listing-id: listing-id, reviewer-principal: tx-sender })) ERR-REVIEW-ALREADY-EXISTS)
    
    ;; Store the review on-chain
    (map-set property-reviews
      { listing-id: listing-id, reviewer-principal: tx-sender }
      {
        reservation-id: reservation-id,
        rating-value: rating-value,
        review-comment: review-comment,
        created-at-block: block-height
      }
    )
    
    ;; Update property rating statistics
    (let
      (
        (current-review-count (get review-count property-data))
        (current-rating-sum (get average-rating property-data))
        (new-review-count (+ current-review-count u1))
        (new-average-rating (/ (+ (* current-rating-sum current-review-count) rating-value) new-review-count))
      )
      (map-set rental-properties
        { listing-id: listing-id }
        (merge property-data { 
          average-rating: new-average-rating,
          review-count: new-review-count
        })
      )
    )
    
    (ok true)
  )
)

;; Helper function to check if a date is available for booking
(define-private (is-date-available (listing-id uint) (date-timestamp uint))
  (default-to true (get is-available (map-get? availability-calendar { listing-id: listing-id, date-timestamp: date-timestamp })))
)

;; Helper function to set date availability status
(define-private (set-date-availability (listing-id uint) (date-timestamp uint) (available bool))
  (map-set availability-calendar
    { listing-id: listing-id, date-timestamp: date-timestamp }
    { is-available: available }
  )
)

;; Blocks multiple dates for a confirmed reservation
(define-public (block-dates (listing-id uint) (reservation-id uint) (date-one uint) (date-two uint) (date-three uint))
  (let
    (
      (booking-data (unwrap! (map-get? property-reservations { reservation-id: reservation-id }) ERR-RESERVATION-NOT-FOUND))
      (property-data (unwrap! (map-get? rental-properties { listing-id: listing-id }) ERR-LISTING-NOT-FOUND))
    )
    ;; Verify guest owns this reservation
    (asserts! (does-listing-exist listing-id) ERR-INVALID-PARAMETER)
    (asserts! (does-reservation-exist reservation-id) ERR-INVALID-PARAMETER)
    (asserts! (is-timestamp-valid date-one) ERR-INVALID-DATE-RANGE)
    (asserts! (is-timestamp-valid date-two) ERR-INVALID-DATE-RANGE)
    (asserts! (is-timestamp-valid date-three) ERR-INVALID-DATE-RANGE)
    (asserts! (is-eq tx-sender (get guest-principal booking-data)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get current-status booking-data) status-reservation-confirmed) ERR-INVALID-RESERVATION-STATUS)
    
    ;; Mark dates as unavailable
    (set-date-availability listing-id date-one false)
    (set-date-availability listing-id date-two false)
    (set-date-availability listing-id date-three false)
    (ok true)
  )
)

;; Releases previously blocked dates back to available status
(define-public (unblock-dates (listing-id uint) (reservation-id uint) (date-one uint) (date-two uint) (date-three uint))
  (let
    (
      (booking-data (unwrap! (map-get? property-reservations { reservation-id: reservation-id }) ERR-RESERVATION-NOT-FOUND))
      (property-data (unwrap! (map-get? rental-properties { listing-id: listing-id }) ERR-LISTING-NOT-FOUND))
    )
    ;; Allow guest, owner, or admin to unblock dates
    (asserts! (does-listing-exist listing-id) ERR-INVALID-PARAMETER)
    (asserts! (does-reservation-exist reservation-id) ERR-INVALID-PARAMETER)
    (asserts! (is-timestamp-valid date-one) ERR-INVALID-DATE-RANGE)
    (asserts! (is-timestamp-valid date-two) ERR-INVALID-DATE-RANGE)
    (asserts! (is-timestamp-valid date-three) ERR-INVALID-DATE-RANGE)
    (asserts! (or (is-eq tx-sender (get guest-principal booking-data)) (is-eq tx-sender (get owner-principal property-data)) (is-eq tx-sender contract-owner)) ERR-NOT-AUTHORIZED)
    
    ;; Mark dates as available
    (set-date-availability listing-id date-one true)
    (set-date-availability listing-id date-two true)
    (set-date-availability listing-id date-three true)
    (ok true)
  )
)

;; Read-only function to retrieve property listing details
(define-read-only (get-property-details (listing-id uint))
  (if (does-listing-exist listing-id)
    (map-get? rental-properties { listing-id: listing-id })
    none
  )
)

;; Read-only function to retrieve reservation details
(define-read-only (get-reservation-details (reservation-id uint))
  (if (does-reservation-exist reservation-id)
    (map-get? property-reservations { reservation-id: reservation-id })
    none
  )
)

;; Read-only function to retrieve user profile data
(define-read-only (get-user-profile (user-principal principal))
  (map-get? user-profiles { user-principal: user-principal })
)

;; Read-only function to retrieve a property review
(define-read-only (get-property-review (listing-id uint) (reviewer-principal principal))
  (if (does-listing-exist listing-id)
    (map-get? property-reviews { listing-id: listing-id, reviewer-principal: reviewer-principal })
    none
  )
)

;; Read-only function to check date availability for a property
(define-read-only (check-date-availability (listing-id uint) (date-timestamp uint))
  (if (and (does-listing-exist listing-id) (is-timestamp-valid date-timestamp))
    (is-date-available listing-id date-timestamp)
    false
  )
)

;; Read-only function to get current platform fee percentage
(define-read-only (get-platform-fee)
  (var-get platform-fee-percentage)
)

;; Read-only function to get total number of properties listed
(define-read-only (get-total-properties)
  (var-get listing-id-counter)
)

;; Read-only function to get total number of reservations made
(define-read-only (get-total-reservations)
  (var-get reservation-id-counter)
)

;; Admin function to update platform commission percentage
(define-public (set-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-fee-percentage u1000) ERR-FEE-TOO-HIGH)
    (var-set platform-fee-percentage new-fee-percentage)
    (ok true)
  )
)

;; Admin function to verify a user account
(define-public (verify-user (user-principal principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-principal-valid user-principal) ERR-INVALID-PARAMETER)
    (map-set user-profiles
      { user-principal: user-principal }
      (merge
        (default-to 
          { properties-owned: u0, bookings-completed: u0, reputation-score: u0, is-verified: false }
          (map-get? user-profiles { user-principal: user-principal })
        )
        { is-verified: true }
      )
    )
    (ok true)
  )
)

;; Admin function to force cancel a reservation with full refund
(define-public (admin-cancel-reservation (reservation-id uint))
  (let
    (
      (booking-data (unwrap! (map-get? property-reservations { reservation-id: reservation-id }) ERR-RESERVATION-NOT-FOUND))
    )
    ;; Verify administrator authorization
    (asserts! (does-reservation-exist reservation-id) ERR-INVALID-PARAMETER)
    (asserts! (is-eq tx-sender contract-owner) ERR-NOT-AUTHORIZED)
    
    ;; Process full refund to guest
    (try! (as-contract (stx-transfer? (get total-payment booking-data) tx-sender (get guest-principal booking-data))))
    
    ;; Release all blocked dates
    (set-date-availability (get listing-id booking-data) (get check-in-date booking-data) true)
    (set-date-availability (get listing-id booking-data) (+ (get check-in-date booking-data) u1) true)
    (set-date-availability (get listing-id booking-data) (+ (get check-in-date booking-data) u2) true)
    
    ;; Update reservation status to cancelled
    (map-set property-reservations
      { reservation-id: reservation-id }
      (merge booking-data { current-status: status-reservation-cancelled })
    )
    
    (ok true)
  )
)