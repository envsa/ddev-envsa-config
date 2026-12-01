#!/usr/bin/env bash
set -eu
# Run from the disposable DDEV project root.
ddev exec composer create-project 'craftcms/craft:^5' /tmp/craft-fixture --no-install --no-scripts --no-interaction
ddev exec cp /tmp/craft-fixture/composer.json.default composer.json
ddev exec cp /tmp/craft-fixture/bootstrap.php /tmp/craft-fixture/craft .
ddev exec cp /tmp/craft-fixture/web/index.php web/
ddev exec cp /tmp/craft-fixture/config/general.php config/
ddev composer require 'putyourlightson/craft-blitz:^5' --no-interaction
ddev exec tee .env >/dev/null <<ENV
CRAFT_APP_ID=apache-fixture
CRAFT_SECURITY_KEY=local-fixture-key
CRAFT_DB_DRIVER=mysql
CRAFT_DB_SERVER=db
CRAFT_DB_DATABASE=db
CRAFT_DB_USER=db
CRAFT_DB_PASSWORD=db
PRIMARY_SITE_URL=https://${PROJNAME}.ddev.site/
ENV
ddev exec php craft install --interactive=0 --username=fixture --password=local-test-only --email=fixture@example.test --site-name=Fixture --site-url="https://${PROJNAME}.ddev.site/"
ddev exec php craft plugin/install blitz --interactive=0
ddev exec php craft install/check
