{
  lib = {
    brand = ./brand.yml;
    footer = {
      left = "[Fixture brand](https://example.org) · Shared *fixture* footer";
      right = [
        {
          text = "Imprint & more";
          href = "https://example.org/imprint";
        }
        {
          icon = "envelope";
          href = "mailto:hello@example.org";
          aria-label = "Email";
        }
      ];
    };
  };
}
