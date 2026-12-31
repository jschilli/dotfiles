.PHONY: all darwin linux test test-install test-skills

all:
	./install --profile auto

darwin:
	./install --profile darwin

linux:
	./install --profile linux

test: test-install test-skills
	zsh ./tests/agentsview-update-launchd-test.zsh

test-install:
	./tests/install-test.sh
	./tests/bootstrap-test.sh

test-skills:
	./tests/sync-agent-skills-test.sh
