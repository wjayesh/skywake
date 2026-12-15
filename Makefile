.PHONY: build chk tst
build:
	./build.sh
chk:
	bash -n build.sh
	for script in Tests/*.sh; do bash -n "$$script" || exit 1; done
	plutil -lint Sources/Info.plist
	./build.sh
	codesign --verify --strict .build/Skywake.app
tst:
	./Tests/run.sh
	./Tests/holdout.sh
	bash Tests/extra-voices.sh
