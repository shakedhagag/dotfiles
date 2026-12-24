-- SchemaStore gives files like 'package.json' completion, hover and validation
-- without a `$schema` field.
return {
  settings = {
    json = {
      schemas = require('schemastore').json.schemas(),
      validate = { enable = true }, -- https://github.com/b0o/SchemaStore.nvim/issues/8
    },
  },
}
