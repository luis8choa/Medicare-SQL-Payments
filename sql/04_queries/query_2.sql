-- Q2: HCPCS codes with more than 5,000 total services
-- Method: total services is SUM(tot_srvcs), not COUNT(*). COUNT(*) would count
--         provider x code rows instead of services actually rendered.
-- Method: GROUP BY hcpcs_cd only (not hcpcs_desc), so a description variant can
--         never split one code into several rows. MAX(hcpcs_desc) returns a
--         representative description.
-- Note: on the full national file almost every code clears 5,000 services, so
--       the threshold filters very little there.
SELECT hcpcs_cd, MAX(hcpcs_desc) AS hcpcs_desc, SUM(tot_srvcs) AS total_services
FROM medicare_provider_service
GROUP BY hcpcs_cd
HAVING SUM(tot_srvcs) > 5000
ORDER BY total_services DESC;
