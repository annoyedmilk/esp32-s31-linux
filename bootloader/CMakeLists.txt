cmake_minimum_required(VERSION 3.16)
include($ENV{IDF_PATH}/tools/cmake/project.cmake)
idf_build_set_property(MINIMAL_BUILD ON)
# ESP-IDF hides only the paths below bootloader/, not external/ and shared/.
get_filename_component(repo ${CMAKE_CURRENT_LIST_DIR}/.. REALPATH)
idf_build_set_property(COMPILE_OPTIONS "-ffile-prefix-map=${repo}=." APPEND)
project(s31-linux-loader)
