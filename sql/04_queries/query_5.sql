-- Q5: Top 3 HCPCS codes by total Medicare payment, per specialty
-- Method: total payment is SUM(tot_srvcs * avg_mdcr_pymt_amt), summed row by row
--         BEFORE ranking. SUM(tot_srvcs) * AVG(avg_mdcr_pymt_amt) is not equivalent:
--         a (specialty, code) group spans many providers, each with its own average.
-- Method: ROW_NUMBER() instead of DENSE_RANK(), so a tie for third place can never
--         return more than 3 rows per specialty.
-- The CTE needs no SELECT DISTINCT: each (provider_type, hcpcs_cd) is already unique
--         after the GROUP BY.
WITH ranked AS (
  SELECT provider_type,
    hcpcs_cd,
    MAX(hcpcs_desc) AS hcpcs_desc,
    ROUND(SUM(tot_srvcs * avg_mdcr_pymt_amt), 2) AS total_paid,
    ROW_NUMBER() OVER (
      PARTITION BY provider_type
      ORDER BY SUM(tot_srvcs * avg_mdcr_pymt_amt) DESC
    ) AS ranking
  FROM medicare_provider_service
  GROUP BY provider_type, hcpcs_cd
)
SELECT provider_type, ranking, hcpcs_cd, hcpcs_desc, total_paid
FROM ranked
WHERE ranking <= 3
ORDER BY provider_type, ranking;
