#!/bin/bash

set -eux

DATE=$(date +%Y%m%d)
KERNEL_VERSION_FILE="kernel_versions_latest_patch.txt"

if [ -n "${1-}" ]; then
    header_dirs=("$1")
else
	KERNEL_VERSIONS=(
        # Skip the 12 first versions (<3.0)
        # $(tail -n +12 ${KERNEL_VERSION_FILE})
		$(git diff --unified=0 ${KERNEL_VERSION_FILE} | sed -n 's/^\+\(.*\)/\1/p' | grep -v '+')
    )
	header_dirs=("${KERNEL_VERSIONS[@]/#/build/}")
fi

for header_dir in "${header_dirs[@]}"; do
    if [ -d "$header_dir" ]; then
        version=$(basename "$header_dir")
        tag_name="${version}-${DATE}"
        echo "Processing $header_dir, tag $tag_name"

        assets=()

        COPYFILE_DISABLE=1 tar czf "${tag_name}.tar.gz" --no-xattrs -C "build" "$version"
        COPYFILE_DISABLE=1 tar cf - --no-xattrs -C "build" "$version" | zstd -19 -o "${tag_name}.tar.zst"

        sha256sum "${tag_name}.tar.gz" >> sha256sums.txt
        sha256sum "${tag_name}.tar.zst" >> sha256sums.txt

        assets+=("${tag_name}.tar.gz")
        assets+=("${tag_name}.tar.zst")

        for sub_dir in "$header_dir"/*; do
            if [ -d "$sub_dir" ]; then
                arch_name=$(basename "$sub_dir")
                archive_name="${version}-${arch_name}"

                COPYFILE_DISABLE=1 tar czf "${archive_name}.tar.gz" --no-xattrs -C "$(dirname "$sub_dir")" "$arch_name"
                COPYFILE_DISABLE=1 tar cf - --no-xattrs -C "$(dirname "$sub_dir")" "$arch_name" | zstd -19 -o "${archive_name}.tar.zst"

                sha256sum "${archive_name}.tar.gz" >> sha256sums.txt
                sha256sum "${archive_name}.tar.zst" >> sha256sums.txt

                assets+=("${archive_name}.tar.gz")
                assets+=("${archive_name}.tar.zst")
            fi
        done

        assets+=("sha256sums.txt")

        git tag "$tag_name"
        git push origin "$tag_name" --tags

        release_body="Release for $tag_name"
        gh release create "$tag_name" -t "$tag_name" -n "$release_body" "${assets[@]}"
        # gh release upload "$tag_name" "${assets[@]}" --clobber

        rm "${assets[@]}"
    fi
done
