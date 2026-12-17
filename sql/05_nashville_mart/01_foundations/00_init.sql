BEGIN;
ANALYZE core.business;
ANALYZE core.checkin;
ANALYZE core.review;
ANALYZE core.tip;
ANALYZE core."user";

DO $scope$
BEGIN
	IF EXISTS(
		SELECT 1  from core.business
		WHERE UPPER(btrim(city)) = 'NASHVILLE' AND UPPER(BTRIM(state)) = 'TN'
			AND (city <> 'Nashville' or state <> 'TN')
	)THEN
		RAISE EXCEPTION 'Normalize city and state in core.business before building this mart';
	END IF;
END;
$scope$;