# Single-user LLM server on an Intel NUC (OVMS + Gemma 4 26B-A4B on the Arc iGPU). See README.md.
.PHONY: install uninstall check
install:          ## install or update the server on this machine (models, 64k export, OVMS + warm-up services)
	scripts/install.sh site.yml
uninstall:        ## stop and remove the services and deployed files (downloaded models are kept)
	scripts/install.sh uninstall.yml
check:            ## static checks (same as CI)
	python3 -m py_compile scripts/*.py
	for f in scripts/*.sh; do bash -n $$f || exit 1; done
	cd ansible && ../.venv/bin/ansible-playbook -i inventory/local.yml site.yml uninstall.yml --syntax-check
