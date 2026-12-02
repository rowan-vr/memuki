/*
 * Memuki licence policy rules for the ORT evaluator. The categories come from
 * license-classifications.yml; docs/COMPLIANCE.md describes the policy.
 *
 * Distributed dependencies are the packages in scopes that .ort.yml does not
 * exclude. Build-time and system-provided scopes are excluded there.
 */

fun licensesIn(category: String) =
    checkNotNull(licenseClassifications.licensesByCategory[category]) {
        "license-classifications.yml has no category '$category'."
    }

val allowed = licensesIn("allow")
val review = licensesIn("review")
val denied = licensesIn("deny")
val appStoreIncompatible = licensesIn("app-store-incompatible")
val noAssertion = setOf(SpdxSingleLicenseExpression.parse("NOASSERTION"))

fun PackageRule.LicenseRule.isIn(licenses: Set<SpdxSingleLicenseExpression>, name: String) =
    object : RuleMatcher {
        override val description = "$name($license)"
        override fun matches() = license in licenses
    }

val howToFix = "Replace the dependency, or document a package-specific exception in .ort.yml. See docs/COMPLIANCE.md."

val ruleSet = ruleSet(ortResult, licenseInfoResolver, resolutionProvider) {
    packageRule("NO_LICENSE") {
        require {
            -isProject()
            -isExcluded()
            -hasLicense()
        }

        error(
            "${pkg.metadata.id.toCoordinates()} has no licence information. Missing metadata does not make a " +
                "dependency permitted.",
            "Find the licence at the source and add a curation with a concluded_license to .ort.yml."
        )
    }

    packageRule("DISTRIBUTED_LICENSE") {
        require {
            -isProject()
            -isExcluded()
        }

        licenseRule("DENIED_LICENSE", LicenseView.CONCLUDED_OR_DECLARED_AND_DETECTED) {
            require {
                -isExcluded()
                +isIn(denied, "isDenied")
            }

            error("${pkg.metadata.id.toCoordinates()} is distributed under $license, which the policy denies.", howToFix)
        }

        licenseRule("REVIEW_LICENSE", LicenseView.CONCLUDED_OR_DECLARED_AND_DETECTED) {
            require {
                -isExcluded()
                +isIn(review, "isReview")
            }

            error(
                "${pkg.metadata.id.toCoordinates()} is distributed under $license, which needs a documented exception.",
                howToFix
            )
        }

        // ScanCode reports NOASSERTION for licence-like text it cannot identify, mostly references such as
        // "see LICENSE" in podspecs. Packages with no identified licence at all fail NO_LICENSE instead.
        licenseRule("UNIDENTIFIED_LICENSE", LicenseView.CONCLUDED_OR_DECLARED_AND_DETECTED) {
            require {
                -isExcluded()
                +isIn(noAssertion, "isNoAssertion")
            }

            warning(
                "${pkg.metadata.id.toCoordinates()} has licence text that ScanCode could not identify.",
                "Check the finding in the ORT web report; curate it in .ort.yml if it is a real licence."
            )
        }

        licenseRule("UNCLASSIFIED_LICENSE", LicenseView.CONCLUDED_OR_DECLARED_AND_DETECTED) {
            require {
                -isExcluded()
                -isIn(noAssertion, "isNoAssertion")
                -isIn(allowed, "isAllowed")
                -isIn(review, "isReview")
                -isIn(denied, "isDenied")
            }

            error(
                "${pkg.metadata.id.toCoordinates()} is distributed under $license, which the policy does not classify.",
                "Classify $license in compliance/ort/license-classifications.yml, or curate the finding in .ort.yml " +
                    "if it is a false positive."
            )
        }

        // App store builds are a separate distribution channel with stricter terms than the AGPL.
        licenseRule("APP_STORE_INCOMPATIBLE", LicenseView.CONCLUDED_OR_DECLARED_AND_DETECTED) {
            require {
                -isExcluded()
                +isIn(appStoreIncompatible, "isAppStoreIncompatible")
            }

            warning(
                "${pkg.metadata.id.toCoordinates()} is under $license, which conflicts with app store terms. Keep it " +
                    "out of app store builds.",
                howToFix
            )
        }
    }

    // Build-time and system-provided dependencies are not distributed, so only denied licences are reported.
    packageRule("NON_DISTRIBUTED_LICENSE") {
        require {
            -isProject()
            +isExcluded()
        }

        licenseRule("DENIED_LICENSE_NOT_DISTRIBUTED", LicenseView.CONCLUDED_OR_DECLARED_AND_DETECTED) {
            require {
                +isIn(denied, "isDenied")
            }

            warning(
                "${pkg.metadata.id.toCoordinates()} is under $license, which the policy denies. It is only used at " +
                    "build time or provided by the system; check that it stays that way.",
                howToFix
            )
        }
    }
}

ruleViolations += ruleSet.violations
