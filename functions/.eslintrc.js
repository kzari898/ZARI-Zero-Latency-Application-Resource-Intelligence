module.exports = {
  env: {
    es6: true,
    node: true,
  },
  parserOptions: {
    "ecmaVersion": 2020,
  },
  extends: [
    "eslint:recommended",
    "google",
  ],
  rules: {
    "no-restricted-globals": ["error", "name", "length"],
    "prefer-arrow-callback": "error",
    "quotes": ["error", "double", {"allowTemplateLiterals": true}],
    // HTML email templates are long template literals; wrapping them would
    // change the email markup, so long strings/templates are allowed.
    "max-len": ["error", {
      "code": 120, "ignoreStrings": true, "ignoreTemplateLiterals": true,
      "ignoreUrls": true, "ignoreComments": true,
    }],
  },
  overrides: [
    {
      files: ["**/*.spec.*"],
      env: {
        mocha: true,
      },
      rules: {},
    },
  ],
  globals: {},
};
