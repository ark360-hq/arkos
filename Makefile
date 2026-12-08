.PHONY: verify gates conformance sbom

verify:
	/bin/bash scripts/verify.sh

gates:
	/bin/bash scripts/verify.sh --gates

conformance:
	/bin/bash .arkos/scripts/check-conformance.sh

sbom:
	/bin/bash scripts/verify.sh --sbom
