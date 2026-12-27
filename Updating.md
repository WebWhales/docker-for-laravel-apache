# Updating the docker-for-laravel-apache images

## Building the "latest" tag

* Check out the `master` branch
* Run: `docker build --pull --no-cache -t webwhales/for-laravel-apache:latest .`
* Run: `docker push webwhales/for-laravel-apache:latest`

## Building a specific tag

*Replace [tag] with an actual tag, like `php8.1`*

* Check out the branch corresponding with the tag, like `php8.1` 
* When the branch has no `.gitattributes` file yet, run: `dos2unix config/docker-entrypoint.sh`
* Run: `docker build --pull --no-cache -t webwhales/for-laravel-apache:[tag] .`
* Run: `docker push webwhales/for-laravel-apache:[tag]`
