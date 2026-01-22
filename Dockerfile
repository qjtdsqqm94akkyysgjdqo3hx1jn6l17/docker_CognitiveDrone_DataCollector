FROM px4io/px4-dev-ros-noetic AS base
ENV DEBIAN_FRONTEND=noninteractive
SHELL [ "/bin/bash", "-o", "pipefail", "-c" ]

ARG UNAME=sim
ARG USE_NVIDIA=1

# Change out the expired ROS key. See more:
# https://discourse.openrobotics.org/t/ros-signing-key-migration-guide/43937#p-93537-how-do-i-migrate-after-june-1st-4
RUN apt-key del "C1CF 6E31 E6BA DE88 68B1  72B4 F42E D6FB AB17 C654" \
  && curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key \
    -o /etc/apt/trusted.gpg.d/ros-archive-keyring.gpg

# Dependencies
RUN apt-get update \
  && apt-get install -y -qq --no-install-recommends \
    python-is-python3 \
    apt-utils \
    libxext6 \
    libx11-6 \
    libglvnd0 \
    libgl1 \
    libglx0 \
    libegl1 \
    libfuse-dev \
    fuse \
    git \
    libpulse-mainloop-glib0 \
    gstreamer1.0-plugins-bad \
    gstreamer1.0-libav \
    gstreamer1.0-gl \
    iputils-ping \
    nano \
    ros-noetic-rviz \
    ros-noetic-mavros \
    ros-noetic-mavros-extras \
    ros-noetic-gazebo-ros-pkgs \
    ros-noetic-gazebo-ros-control \
    python3-dev \
    python3-opencv \
    python3-wxgtk4.0 \
    python3-pip \
    python3-matplotlib \
    python3-lxml \
    python3-pygame \
  && rm -rf /var/lib/apt/lists/* /var/cache/

# Python deps
RUN sudo pip install PyYAML MAVProxy

# User
RUN adduser --disabled-password --gecos '' $UNAME
RUN adduser $UNAME sudo
RUN echo '%sudo ALL=(ALL) NOPASSWD:ALL' >> /etc/sudoers
ENV HOME=/home/$UNAME
USER $UNAME

# ROS vars
RUN printf '%s\n' '' \
  'source /opt/ros/noetic/setup.bash --extend' \
  'source /home/sim/ardupilot_docker/catkin_ws/devel/setup.bash --extend' \
  'source /home/sim/ardupilot/Tools/completion/completion.bash --extend' \
  'source /usr/share/gazebo-11/setup.bash --extend' \
  >> ~/.bashrc


#  Build and install ardupilot_gazebo
WORKDIR $HOME
RUN git clone https://github.com/khancyr/ardupilot_gazebo \
  && cd ardupilot_gazebo \
  && mkdir build \
  && cd build \
  && cmake .. \
  && make -j$(nproc) \
  && sudo make install \
  && cd .. && git clean -d -f -x

# Nvidia GPU vars
ENV NVIDIA_VISIBLE_DEVICES=all
ENV NVIDIA_DRIVER_CAPABILITIES=graphics,utility,compute
RUN if [[ -z "${USE_NVIDIA}" ]] ;\
      then printf "export QT_GRAPHICSSYSTEM=native" >> /home/${UNAME}/.bashrc ;\
      else echo "Native rendering support disabled" ;\
    fi

WORKDIR $HOME
RUN wget https://raw.githubusercontent.com/mavlink/mavros/master/mavros/scripts/install_geographiclib_datasets.sh
RUN sudo bash ./install_geographiclib_datasets.sh

# install-prereqs-ubuntu.sh already do this
# RUN sudo usermod -a -G dialout $UNAME

# This is not very efficient :(
WORKDIR $HOME
RUN git clone https://github.com/ArduPilot/ardupilot.git
RUN sudo mkdir -p /var/cache/apt/archives/partial \
  && cd ardupilot/ \
  && USER=$UNAME bash Tools/environment_install/install-prereqs-ubuntu.sh -y \
  && sudo rm -rf /var/lib/apt/lists/* /var/cache/

# Symbolically (and blindly) link RealSensePlugin
RUN sudo ln -s $HOME/ardupilot_docker/gazebo-realsense/gzrs/RealSensePlugin.hh /usr/include/gazebo-11/gazebo/plugins/

# otherwise user can't access the models
RUN sudo usermod -a -G root $UNAME

# Add terminal commands & other variables
RUN printf '%s\n' \
  '' \
  'export PATH="/usr/bin:$PATH:$HOME/.local/bin"' \
  'export PATH=$PATH:$HOME/ardupilot/Tools/autotest' \
  'export PATH=/usr/lib/ccache:$PATH' \
  'export GAZEBO_MODEL_PATH=$GAZEBO_MODEL_PATH:/usr/share/gazebo-11/models:$HOME/ardupilot_gazebo/models' \
  'export GAZEBO_RESOURCE_PATH=$GAZEBO_RESOURCE_PATH:/usr/share/gazebo-11/worlds' \
  ''  \
  "alias copy_realsense_plugin='sudo cp /home/sim/ardupilot_docker/gazebo-realsense/gzrs/RealSensePlugin.hh /usr/include/gazebo-11/gazebo/plugins/'" \
  "alias run='roslaunch drone_sim launch_world.launch'" \
  "alias rec='roslaunch drone_sim record.launch'" \
  >> ~/.bashrc
