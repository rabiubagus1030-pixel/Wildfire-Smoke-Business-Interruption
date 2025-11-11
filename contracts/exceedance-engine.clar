;; title: exceedance-engine
;; version: 1.0.0
;; summary: Exceedance calculation engine for AQI threshold monitoring
;; description: Tracks AQI exceedance events (AQI > 200) and computes
;;              population-weighted exposure metrics within defined geographic areas

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u200))
(define-constant err-invalid-params (err u201))
(define-constant err-period-not-found (err u202))
(define-constant err-location-not-found (err u203))
(define-constant err-period-not-active (err u204))
(define-constant err-invalid-radius (err u205))

;; AQI threshold for "Very Unhealthy" air quality
(define-constant aqi-threshold u200)

;; Maximum radius in kilometers (for validation)
(define-constant max-radius-km u1000)

;; Population density scaling factor
(define-constant pop-density-scale u10000)

;; data vars
(define-data-var engine-admin principal contract-owner)
(define-data-var total-periods uint u0)
(define-data-var total-exceedances uint u0)

;; data maps
;; Monitoring periods for different locations
(define-map monitoring-periods
  { period-id: uint }
  {
    location-id: uint,
    start-block: uint,
    end-block: uint,
    center-lat: int,
    center-lon: int,
    radius-km: uint,
    active: bool,
    total-exceedance-hours: uint
  }
)

;; Hourly exceedance tracking
(define-map exceedance-events
  { period-id: uint, hour-index: uint }
  {
    aqi-value: uint,
    pm25-value: uint,
    exceeded: bool,
    block-height: uint,
    timestamp: uint
  }
)

;; Population-weighted exposure calculations
(define-map exposure-metrics
  { period-id: uint }
  {
    total-exposure-hours: uint,
    population-affected: uint,
    weighted-exposure: uint,
    max-aqi-recorded: uint,
    calculation-complete: bool
  }
)

;; Geographic areas and population data
(define-map area-population
  { location-id: uint }
  {
    population: uint,
    density-per-km2: uint,
    total-area-km2: uint
  }
)

;; Exceedance summary by location
(define-map location-summary
  { location-id: uint }
  {
    total-monitoring-periods: uint,
    lifetime-exceedance-hours: uint,
    last-exceedance-block: uint
  }
)

;; Administrative functions
(define-public (set-engine-admin (new-admin principal))
  (begin
    (asserts! (is-eq tx-sender (var-get engine-admin)) err-unauthorized)
    (ok (var-set engine-admin new-admin))
  )
)

;; Period management
(define-public (create-monitoring-period (period-id uint) (location-id uint) (start uint) (end uint) 
                                         (lat int) (lon int) (radius uint))
  (begin
    (asserts! (is-eq tx-sender (var-get engine-admin)) err-unauthorized)
    (asserts! (< start end) err-invalid-params)
    (asserts! (<= radius max-radius-km) err-invalid-radius)
    
    (map-set monitoring-periods
      { period-id: period-id }
      {
        location-id: location-id,
        start-block: start,
        end-block: end,
        center-lat: lat,
        center-lon: lon,
        radius-km: radius,
        active: true,
        total-exceedance-hours: u0
      }
    )
    
    (var-set total-periods (+ (var-get total-periods) u1))
    (ok true)
  )
)

(define-public (set-area-population (location-id uint) (population uint) (density uint) (area uint))
  (begin
    (asserts! (is-eq tx-sender (var-get engine-admin)) err-unauthorized)
    (ok (map-set area-population
      { location-id: location-id }
      { population: population, density-per-km2: density, total-area-km2: area }
    ))
  )
)

;; Exceedance recording
(define-public (record-hourly-reading (period-id uint) (hour-index uint) (aqi uint) (pm25 uint))
  (let
    (
      (period (unwrap! (map-get? monitoring-periods { period-id: period-id }) err-period-not-found))
      (is-exceeded (> aqi aqi-threshold))
    )
    (asserts! (is-eq tx-sender (var-get engine-admin)) err-unauthorized)
    (asserts! (get active period) err-period-not-active)
    (asserts! (and (>= stacks-block-height (get start-block period)) 
                   (<= stacks-block-height (get end-block period))) err-period-not-active)
    
    ;; Record the event
    (map-set exceedance-events
      { period-id: period-id, hour-index: hour-index }
      {
        aqi-value: aqi,
        pm25-value: pm25,
        exceeded: is-exceeded,
        block-height: stacks-block-height,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update period exceedance count if threshold exceeded
    (if is-exceeded
      (begin
        (map-set monitoring-periods
          { period-id: period-id }
          (merge period { total-exceedance-hours: (+ (get total-exceedance-hours period) u1) })
        )
        (var-set total-exceedances (+ (var-get total-exceedances) u1))
        (ok true)
      )
      (ok true)
    )
  )
)

;; Exposure calculation
(define-public (calculate-exposure (period-id uint))
  (let
    (
      (period (unwrap! (map-get? monitoring-periods { period-id: period-id }) err-period-not-found))
      (location-id (get location-id period))
      (pop-data (unwrap! (map-get? area-population { location-id: location-id }) err-location-not-found))
      (exceedance-hours (get total-exceedance-hours period))
      (affected-pop (calculate-affected-population (get population pop-data) (get radius-km period)))
      (weighted-exp (/ (* exceedance-hours affected-pop) pop-density-scale))
    )
    (asserts! (is-eq tx-sender (var-get engine-admin)) err-unauthorized)
    
    (ok (map-set exposure-metrics
      { period-id: period-id }
      {
        total-exposure-hours: exceedance-hours,
        population-affected: affected-pop,
        weighted-exposure: weighted-exp,
        max-aqi-recorded: u0,
        calculation-complete: true
      }
    ))
  )
)

;; Private helper functions
(define-private (calculate-affected-population (total-pop uint) (radius uint))
  ;; Simplified calculation: population scales with area (pi * radius^2)
  ;; Using approximation: affected = total-pop * (radius / 100)^2
  (let
    (
      (radius-factor (/ (* radius radius) u10000))
    )
    (/ (* total-pop radius-factor) u100)
  )
)

;; Read-only functions
(define-read-only (get-monitoring-period (period-id uint))
  (map-get? monitoring-periods { period-id: period-id })
)

(define-read-only (get-exceedance-event (period-id uint) (hour-index uint))
  (map-get? exceedance-events { period-id: period-id, hour-index: hour-index })
)

(define-read-only (get-exposure-metrics (period-id uint))
  (map-get? exposure-metrics { period-id: period-id })
)

(define-read-only (get-area-population (location-id uint))
  (map-get? area-population { location-id: location-id })
)

(define-read-only (get-total-exceedance-hours (period-id uint))
  (match (map-get? monitoring-periods { period-id: period-id })
    period (ok (get total-exceedance-hours period))
    (err err-period-not-found)
  )
)

(define-read-only (check-if-exceeded (period-id uint) (hour-index uint))
  (match (map-get? exceedance-events { period-id: period-id, hour-index: hour-index })
    event (ok (get exceeded event))
    (ok false)
  )
)

(define-read-only (is-period-active (period-id uint))
  (match (map-get? monitoring-periods { period-id: period-id })
    period (ok (get active period))
    (err err-period-not-found)
  )
)

(define-read-only (get-total-periods)
  (ok (var-get total-periods))
)

(define-read-only (get-total-exceedances)
  (ok (var-get total-exceedances))
)

(define-read-only (get-engine-admin)
  (ok (var-get engine-admin))
)

;; Calculate if a specific AQI value exceeds threshold
(define-read-only (exceeds-threshold (aqi-value uint))
  (ok (> aqi-value aqi-threshold))
)

