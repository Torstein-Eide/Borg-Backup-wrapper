#!/usr/bin/python3
import os
import requests
import shutil
import subprocess
from lastversion import has_update
import logging
import argparse
import tempfile

## Author Torstein Eide
## License: MIT


# Function to download a file from a URL
def download_file(url, local_filename):
    with requests.get(url, stream=True) as r:
        r.raise_for_status()
        with open(local_filename, 'wb') as f:
            for chunk in r.iter_content(chunk_size=8192):
                f.write(chunk)
    return local_filename

# Function to get the current version of bin
def get_current_version(program_path):
    if os.path.exists(program_path):
        try:
            output = subprocess.check_output([program_path, "-V"], stderr=subprocess.DEVNULL).decode("utf-8")
            current_version = output.strip().split(" ")[1]
            logging.info(f"Current {program_path} version: {current_version}")
        except (subprocess.CalledProcessError, IndexError):
            current_version = "0.0.0"
    else:
        current_version = "0.0.0"
    return current_version


# Function to download the latest version of bin
def download_latest(current_version, program_name, repo, bin_path, cpu, glic):
    latest_version = has_update(repo=repo, current_version=current_version, )
    if latest_version:
        logging.info(f"Latest {program_name} version available: {latest_version}")
        ## scrutiny-web-linux-amd64
        base_url = f"https://github.com/{repo}/releases/download/{latest_version}/"
        # https://github.com/borgbackup/borg/releases/download/1.2.7/borg-linuxnewer64

        # Download bin binary
        binary_url = f"{base_url}{program_name}-linux{glic}{cpu}"
        binary_file = f"{program_name}"

        os.chdir(temp_dir.name)
        logging.info(f"Downloading {binary_file}")
        # Download
        download_file(binary_url, binary_file)

       # Move binary file to $bin_path
        logging.info(f"Moving {binary_file} to {bin_path}")
        try:
            shutil.move(binary_file, bin_path)
        except PermissionError:
            logging.error(f"Permission denied. Unable to move {binary_file} to {bin_path}. RUnning as root and try again. Aborting.")
            return


        # Set executable permissions
        logging.info(f"Setting permissions on {bin_path}")
        os.chmod(bin_path, 0o755)

        # Verify version
        new_version = get_current_version(bin_path)
        if new_version == latest_version:
            logging.info("New version installed and verified.")
        else:
            logging.error("Verification failed. Installed version differs from the expected version.")

    else:
        logging.info("No update is available for bogrbackup. You're up to date.")

if __name__ == "__main__":

    import signal
    import sys

    repo = "borgbackup/borg" # Scrutiny github repo

    def signal_handler(sig, frame):
        logging.error('You pressed Ctrl+C!')
        logging.debug("Cleaning up and exiting")
        temp_dir.cleanup()
        sys.exit(0)

    signal.signal(signal.SIGINT, signal_handler)

    parser = argparse.ArgumentParser(description="Installs and updates the latest version of borg backup binary.",
                                     prog="download_last_version.py")
    parser.add_argument("--loglevel", help="Set the log level",
                        choices=["DEBUG", "INFO", "WARNING", "ERROR", "CRITICAL"],
                        default="INFO")
    parser.add_argument("--dest", help="Set the destination",
                        default="/usr/local/bin")
    parser.add_argument("--glibc", help="read: 00_README.txt, in the release, newer=glibc2.36, new=glibc2.31, \"\"=glibc2.28, old=glibc2.24",
                        default="newer",
                        choices=["new", "newer", "old", ""])
    args = parser.parse_args()
    logging.basicConfig(level=args.loglevel, format='%(asctime)s - %(levelname)s - %(message)s')

    cpu_type = "64"

    prog = ("borg")


    temp_dir = tempfile.TemporaryDirectory()
    temp_dir = temp_dir
    logging.debug(f"Temp dir: {temp_dir.name}")


    bin_path = args.dest +"/"+ prog
    logging.info(f"## {prog} ")

    current_version = get_current_version(bin_path)
    logging.info ("current version is: "+current_version)
    download_latest(current_version, prog, repo=repo, bin_path=bin_path, cpu=cpu_type, glic=args.glibc)


    logging.debug("Cleaning up and exiting")
    temp_dir.cleanup()  # This will delete the temporary directory
