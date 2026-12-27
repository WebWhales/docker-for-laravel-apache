# docker-for-laravel-apache

This Docker repository is built to be used by [Web Whales](https://webwhales.nl) developers to develop Laravel application, but any other developer may use our repository as well.


## Using this image

When you're about to use this image, you can use the files you'll find in the templates folder in [the repository on GitHub](https://github.com/WebWhales/docker-for-laravel-apache).

When using our template files, follow these steps to start using this image:
* Copy all files under `/templates` to the root of your project directory
* In the `docker-compose.yml`:
  * Change container names when using multiple docker set ups simultaneously
  * Change the `hostname` directives
    * Tip: the *.localhost tld points to your local machine automatically on Windows
  * Change ports when necessary
  * Change the database details and/or root password when necessary
    * The database root password is used by phpMyAdmin
    * When you change the database user, make sure to also change it in the `.docker/conf/mysql/docker-entrypoint-initdb.d/create_test_database.sql` file
* Run `docker-compose up -d` from the root of your project directory


## User and file permissions

The `web` container's shell and commands run as `www-data`, which has UID and GID 1000. That's the same as the default
user in WSL and on most Linux systems, so files created by the web server, the container's shell and yourself all have
the same owner. Run `id` in WSL to check your own UID.

* Use `sudo` inside the container when you need root, for example `sudo apt-get update`. You can also open a root shell
  with `docker compose exec -u root web bash`.
* Programs in `.docker/conf/supervisor-site.conf` run as root, unless you set `user=www-data`.

### Upgrading existing projects

Older versions of this image ran as root. After pulling a version that runs as `www-data`:

* Recreate the container with `docker compose up -d`
* Fix the owner of existing files once. This skips the `.docker` folder, because that can contain data of other
  containers:
  `docker compose exec -u root web find /var/www/html -path /var/www/html/.docker -prune -o -exec chown -h www-data:www-data {} +`
* Copy `templates/.docker/.gitattributes` to the `.docker` folder of your project, to keep Windows line endings out of
  the files that are used in the containers
* Copy the `perg` and `pera` aliases from `templates/.docker/.bashrc`
* Copy the `stop_grace_period` setting of the `web` container from `templates/docker-compose.yml`


## Node version

The image contains the Node LTS version that was the latest when the image was built. To use another version, set
`NODE_VERSION` in the `.env` file of your project, for example `NODE_VERSION=22` or `NODE_VERSION=22.12.0`, and run
`docker compose up -d`. If that version can't be installed, for example because you're offline, the container logs a
warning and uses the version that is already installed.


## PHP settings

The image allows uploads up to 100 MB and sets the memory limit to 512 MB. You can override these and other settings in
`.docker/conf/php-site.ini`. Restart the container to apply them.


## HTTPS

Each container generates its own self-signed certificate for `localhost` and `*.localhost`. To use HTTPS, uncomment the
`APP_SSL_PORT` line in `docker-compose.yml` and browse to `https://localhost:8443`. Your browser shows a warning, because
it doesn't trust the certificate. A new certificate is generated when the container is recreated. To use your own
certificate, mount it as `/etc/ssl/localhost.crt` and `/etc/ssl/localhost.key`.


## Xdebug

The web container contains Xdebug. It should work out of the box, but you might need to set up some settings in your
IDE or browser.

Xdebug makes PHP slower, even when you're not debugging. To turn it off, set `XDEBUG_MODE=off` in the `.env` file of your
project and run `docker compose up -d`. To turn it off for a single command, use `XDEBUG_MODE=off php artisan ...`. You can
also use other [Xdebug modes](https://xdebug.org/docs/all_settings#mode), like `XDEBUG_MODE=debug,coverage`.

To use Xdebug in your browser:
* Download a Xdebug browser extension ([example](https://chrome.google.
  com/webstore/detail/xdebug-helper/eadndfjplgieldjbigjakmdgkmoaaaoc));
* Set up a "PHP Remote Debug" configuration in the "Run/Debug Configuration" menu;
  1. ![Edit configurations](docs/images/edit-configurations.png)
  2. ![Add new configuration](docs/images/add-new-configuration.png)
  3. Set up a new server if it doesn't exist yet:
  ![Set up a new server](docs/images/set-up-new-server.png)
  4. Configure the PHP Remote Debug configuration for Xdebug:
  ![PHP Remote Debug configuration for Xdebug](docs/images/php-remote-debug-configuration.png)
* Activate the "Start listenig for PHP Debug Connections" toggle;
  
  ![Xdebug listener toggle](docs/images/xdebug-listener-toggle.png)
* Set some breakpoints in the code and browse to the website.

To use Xdebug with PHPUnit:
* Configure the PHP interpreter to use the web container;
  ![PHP interpreter using Docker](docs/images/php-interpreter-using-docker.png)
* Set up a "PHPUnit" configuration in the "Run/Debug Configuration" menu;
  ![img.png](docs/images/phpunit-configuration.png)
* Set some breakpoints in the code and run a test using the "Run Test" buttons on test class or test method level.


## Bonus: some tips to help you on your way

* The `web` container contains the following command line tools:
  * `composer`
  * `nano`
  * `nodejs`, `npm`, `yarn` and `n`
  * `pie`, the successor of `pecl`, to install more PHP extensions
  * `laravel/installer`
  * `supervisorctl`, for example `supervisorctl status` or `supervisorctl restart apache2`
* Files you put in the `.docker/data/phpmyadmin/uploads` folder become available for importing within phpMyAdmin