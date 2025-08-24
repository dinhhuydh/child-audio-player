PROJECT := ChildAudioPlayer.xcodeproj
SCHEME  := ChildAudioPlayer
CONFIG  ?= Debug
SDK     ?= iphonesimulator
DERIVED ?= ./DerivedData

.PHONY: build clean open

build:
	@xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration $(CONFIG) -sdk $(SDK) -derivedDataPath $(DERIVED) build

clean:
	rm -rf $(DERIVED) build *.xcarchive *.xcresult

open:
	open $(PROJECT)

