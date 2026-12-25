-- Q4: Facility vs non-facility services by state
-- Method: services are SUM(tot_srvcs), not COUNT(*) rows, consistent with Q2.
-- place_of_srvc: F = facility, O = non-facility.
-- Filter: states need more than 200 records.
SELECT state_abbr,
  SUM(tot_srvcs) AS total_services,
  SUM(CASE WHEN place_of_srvc = 'F' THEN tot_srvcs ELSE 0 END) AS facility_services,
  SUM(CASE WHEN place_of_srvc = 'O' THEN tot_srvcs ELSE 0 END) AS non_facility_services,
  ROUND(SUM(CASE WHEN place_of_srvc = 'F' THEN tot_srvcs ELSE 0 END) * 100.00
        / NULLIF(SUM(tot_srvcs), 0), 2) AS facility_ratio
FROM medicare_provider_service
WHERE place_of_srvc IS NOT NULL
GROUP BY state_abbr
HAVING COUNT(*) > 200
ORDER BY facility_ratio DESC;
