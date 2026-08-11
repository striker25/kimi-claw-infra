
.PHONY: bootstrap verify diagnostics inventory rollback lint test

bootstrap:
	sudo ./bootstrap.sh

verify:
	sudo ./verify.sh

diagnostics:
	sudo ./scripts/diagnostics.sh

inventory:
	sudo ./scripts/inventory.sh

rollback:
	sudo ./rollback.sh

lint:
	@find . -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n
	@echo "bash -n: OK"

test:
	@./scripts/self-test.sh
