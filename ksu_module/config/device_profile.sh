# Target-device gate for the KernelSU module.
# Sourced by customize.sh (install time) and service.sh (boot time).

# Samsung Galaxy A15 4G / Helio G99. The wildcard covers regional variants
# such as SM-A155F/DS while still excluding the 5G A156 models.
EXPECTED_MODEL="SM-A155F*"

# One UI major generation. "9" matches both "9.0" and numeric values such as
# 90000 / 90100 from ro.build.version.oneui.
EXPECTED_ONEUI_MAJOR="9"

# Set to 0 to skip the One UI check and rely on the model check only.
REQUIRE_ONEUI=1
