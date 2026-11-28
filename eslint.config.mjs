import DiscourseRecommended from "@discourse/lint-configs/eslint";

// The upstream config converts file URLs to paths without handling Windows drives.
export default DiscourseRecommended.map((config) => {
  const babelOptions = config.languageOptions?.parserOptions?.babelOptions;
  if (!babelOptions) {
    return config;
  }
  return {
    ...config,
    languageOptions: {
      ...config.languageOptions,
      parserOptions: {
        ...config.languageOptions.parserOptions,
        babelOptions: {
          ...babelOptions,
          plugins: babelOptions.plugins.map(([path, options]) => [
            path.replace(/^\/([A-Za-z]:\/)/, "$1"),
            options,
          ]),
        },
      },
    },
  };
});
