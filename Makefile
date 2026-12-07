TF_DIRS := . examples/single-service examples/multi-tenant/platform \
           examples/multi-tenant/teams/payments examples/multi-tenant/teams/search examples/multi-tenant/teams/growth

.PHONY: fmt validate lint test check

fmt:
	terraform fmt -recursive

validate:
	terraform fmt -check -recursive
	@for d in $(TF_DIRS); do echo "== $$d"; terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d validate || exit 1; done

lint:
	tflint --init
	tflint --recursive
	checkov -d . --config-file .checkov.yaml --quiet --skip-path .venv

test:
	pytest
	@for d in . modules/service modules/parking; do echo "== terraform test $$d"; terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d test || exit 1; done

check: validate lint test
