import assert from "node:assert/strict";
import test from "node:test";
import { legalPathFromDocsHash } from "./docsRedirect.js";

test("paywall #privacy and empty hash go to the privacy policy", () => {
  assert.equal(legalPathFromDocsHash(""), "/talivo/privacy/");
  assert.equal(legalPathFromDocsHash("#privacy"), "/talivo/privacy/");
  assert.equal(legalPathFromDocsHash("#"), "/talivo/privacy/");
});

test("paywall #terms goes to terms of use", () => {
  assert.equal(legalPathFromDocsHash("#terms"), "/talivo/terms/");
  assert.equal(legalPathFromDocsHash("#terms-and-conditions"), "/talivo/terms/");
});
