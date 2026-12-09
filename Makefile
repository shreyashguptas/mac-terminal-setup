.DEFAULT_GOAL := help
.PHONY: help install test update

help:
	@echo "make install   set up (or bring up to date) this Mac's terminal"
	@echo "make test      try make install in a throwaway home folder first"
	@echo "make update    run upall: update this setup and every package manager"

install:
	@./scripts/install.sh

test:
	@./tests/sandbox-test.sh

update:
	@zsh -i -c upall
