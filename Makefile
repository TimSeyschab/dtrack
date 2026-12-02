.PHONY: install plan destroy cluster-install cluster-plan cluster-destroy dependency-track-install dependency-track-plan

install plan destroy cluster-install cluster-plan cluster-destroy dependency-track-install dependency-track-plan:
	@bash scripts/provision-dependency-track.sh $@
