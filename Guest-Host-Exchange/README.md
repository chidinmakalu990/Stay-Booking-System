# Decentralized Short-Term Property Rental Platform

A trustless marketplace smart contract built on the Stacks blockchain that enables property owners to list rentals and guests to book stays without intermediaries.

## Overview

This smart contract implements a complete property rental marketplace with automated escrow, reputation tracking, calendar management, and dispute resolution capabilities. All transactions and data are stored on-chain, ensuring transparency and eliminating the need for trusted third parties.

## Core Features

### Property Management
- Property owners can register new rental listings with detailed descriptions
- Update pricing and availability status
- Track booking history and performance metrics
- Receive automated payments upon reservation completion

### Booking System
- Guests can search and book available properties
- Automated date availability checking
- Secure escrow system holds payments until checkout
- Support for up to 365-night stays
- Cancellation with 90% refund policy

### Review System
- Guests can submit ratings (1-5 stars) and written reviews
- Automatic calculation of average property ratings
- One review per guest per property
- Reviews can only be submitted after completed stays

### User Profiles
- Track properties owned and bookings completed
- Reputation scoring system
- Admin-verified user status
- Activity history

## Contract Functions

### Public Functions for Property Owners

**register-property**
```clarity
(register-property 
  (property-title (string-ascii 100))
  (property-description (string-ascii 500))
  (location-description (string-ascii 100))
  (price-per-night uint)
  (guest-capacity uint))
```
Creates a new property listing. Returns the new listing ID.

**update-listing-status**
```clarity
(update-listing-status (listing-id uint) (new-status uint))
```
Toggle property between active (1) and inactive (2) status.

**update-property-price**
```clarity
(update-property-price (listing-id uint) (new-price uint))
```
Update the nightly rental rate for a property.

### Public Functions for Guests

**book-property**
```clarity
(book-property (listing-id uint) (check-in-date uint) (check-out-date uint))
```
Create a new reservation. Transfers payment to escrow. Returns reservation ID.

**cancel-reservation**
```clarity
(cancel-reservation (reservation-id uint))
```
Cancel a confirmed reservation before check-in. Returns 90% refund to guest.

**submit-review**
```clarity
(submit-review (listing-id uint) (reservation-id uint) (rating-value uint) (review-comment (string-ascii 500)))
```
Submit a rating and review after completing a stay.

### Public Functions for Any User

**complete-reservation**
```clarity
(complete-reservation (reservation-id uint))
```
Finalizes a reservation after checkout date, releasing payment to property owner.

**block-dates**
```clarity
(block-dates (listing-id uint) (reservation-id uint) (date-one uint) (date-two uint) (date-three uint))
```
Manually block specific dates for a reservation.

**unblock-dates**
```clarity
(unblock-dates (listing-id uint) (reservation-id uint) (date-one uint) (date-two uint) (date-three uint))
```
Release previously blocked dates. Can be called by guest, owner, or admin.

### Admin Functions

**set-platform-fee**
```clarity
(set-platform-fee (new-fee-percentage uint))
```
Update the platform commission rate (max 10%). Default is 2.5%.

**verify-user**
```clarity
(verify-user (user-principal principal))
```
Mark a user account as verified.

**admin-cancel-reservation**
```clarity
(admin-cancel-reservation (reservation-id uint))
```
Force cancel any reservation with full refund to guest.

### Read-Only Functions

**get-property-details**
```clarity
(get-property-details (listing-id uint))
```
Retrieve complete property information.

**get-reservation-details**
```clarity
(get-reservation-details (reservation-id uint))
```
Retrieve complete reservation information.

**get-user-profile**
```clarity
(get-user-profile (user-principal principal))
```
Retrieve user profile and statistics.

**get-property-review**
```clarity
(get-property-review (listing-id uint) (reviewer-principal principal))
```
Retrieve a specific review for a property.

**check-date-availability**
```clarity
(check-date-availability (listing-id uint) (date-timestamp uint))
```
Check if a specific date is available for booking.

**get-platform-fee**
```clarity
(get-platform-fee)
```
Get current platform fee percentage (in basis points).

**get-total-properties**
```clarity
(get-total-properties)
```
Get total number of properties registered.

**get-total-reservations**
```clarity
(get-total-reservations)
```
Get total number of reservations made.

## Payment Flow

1. Guest books property by calling `book-property`
2. Total payment (nightly rate × nights + platform fee) is transferred to contract escrow
3. Dates are automatically blocked in the availability calendar
4. After checkout date passes, anyone can call `complete-reservation`
5. Property owner receives payment minus platform fee
6. Platform fee remains in contract for admin withdrawal

## Fee Structure

- Default platform fee: 2.5% (250 basis points)
- Cancellation penalty: 10% of total payment
- Maximum platform fee: 10% (1000 basis points)

## Status Codes

### Listing Status
- Active: 1
- Inactive: 2

### Reservation Status
- Pending: 1
- Confirmed: 2
- Completed: 3
- Cancelled: 4

## Error Codes

- ERR-NOT-AUTHORIZED (100): Caller lacks permission
- ERR-LISTING-NOT-FOUND (101): Invalid listing ID
- ERR-RESERVATION-NOT-FOUND (102): Invalid reservation ID
- ERR-INVALID-DATE-RANGE (103): Check-in/out dates are invalid
- ERR-DATES-NOT-AVAILABLE (104): Requested dates are booked
- ERR-PAYMENT-INSUFFICIENT (105): Insufficient funds for booking
- ERR-INVALID-RESERVATION-STATUS (106): Operation not allowed in current status
- ERR-REVIEW-ALREADY-EXISTS (107): User already reviewed this property
- ERR-RATING-OUT-OF-RANGE (108): Rating must be 1-5
- ERR-LISTING-ALREADY-EXISTS (109): Listing ID collision
- ERR-CHECKOUT-NOT-PASSED (110): Action requires checkout date to pass
- ERR-INVALID-PARAMETER (111): Invalid function parameter
- ERR-STRING-CANNOT-BE-EMPTY (112): Required string field is empty
- ERR-PRICE-MUST-BE-POSITIVE (400): Price must be greater than zero
- ERR-CAPACITY-OUT-OF-RANGE (401): Guest capacity must be 1-100
- ERR-STATUS-INVALID (402): Invalid status value
- ERR-FEE-TOO-HIGH (403): Platform fee exceeds maximum

## Security Considerations

- All payments are held in contract escrow until completion
- Reservation cancellations must occur before check-in date
- Only property owners can modify their listings
- Only guests can cancel their own reservations
- Admin functions are restricted to contract owner
- String inputs are validated for non-empty values
- Numeric inputs are validated for acceptable ranges
- Principal addresses are validated against burn address