// ioBroker eslint template configuration file for js and ts files
import config from '@iobroker/eslint-config';

export default [
    ...config,
    {
        ignores: ['.dev-server/', '.vscode/', '*.test.js', 'test/**/*.js', '*.config.mjs', 'build', 'admin/build', 'admin/words.js', 'admin/admin.d.ts', '**/adapter-config.d.ts', 'tools/'],
    },
    {
        rules: {
            'jsdoc/require-jsdoc': 'off',
            'jsdoc/require-param': 'off',
            // Plain JavaScript, type-checked by tsc (tsconfig.json) through JSDoc type annotations
            'jsdoc/check-tag-names': ['warn', { typed: false }],
            'jsdoc/reject-any-type': 'off',
        },
    },
];
