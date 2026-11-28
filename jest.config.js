const { jestConfig } = require("@salesforce/sfdx-lwc-jest/config");

module.exports = {
  ...jestConfig,
  modulePathIgnorePatterns: ["<rootDir>/.localdevserver"],
  testPathIgnorePatterns: [
    "<rootDir>/node_modules/",
    "<rootDir>/.sfdx/",
    "<rootDir>/.sf/",
    "<rootDir>/.claude/"
  ]
};
